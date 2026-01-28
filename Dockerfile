# Build argument for base image selection
ARG BASE_IMAGE=nvidia/cuda:13.0.1-cudnn-devel-ubuntu24.04
#ARG BASE_IMAGE=nvidia/cuda:13.0.1-cudnn-runtime-ubuntu24.04


# Stage 1: Base image with common dependencies
FROM ${BASE_IMAGE} AS base

# Build arguments for this stage with sensible defaults for standalone builds
ARG COMFYUI_VERSION=latest
ARG CUDA_VERSION_FOR_COMFY
ARG PYTORCH_INDEX_URL=https://download.pytorch.org/whl/cu130
ARG ENABLE_PYTORCH_UPGRADE=false
ARG MODEL_TYPE=base

# Prevents prompts from packages asking for user input during installation
ENV DEBIAN_FRONTEND=noninteractive
# Prefer binary wheels over source distributions for faster pip installations
ENV PIP_PREFER_BINARY=1
# Ensures output from python is printed immediately to the terminal without buffering
ENV PYTHONUNBUFFERED=1
# Speed up some cmake builds
ENV CMAKE_BUILD_PARALLEL_LEVEL=8

# Install Python, git and other necessary tools
RUN apt-get update && apt-get install -y software-properties-common ca-certificates \
  && add-apt-repository -y ppa:deadsnakes/ppa \
  && apt-get update && apt-get install -y \
  python3.13 \
  python3.13-venv \
  python3.13-dev \
  git \
  wget \
  libgl1 \
  libglib2.0-0 \
  libsm6 \
  libxext6 \
  libxrender1 \
  ffmpeg \
  && ln -sf /usr/bin/python3.13 /usr/bin/python

# Clean up to reduce image size
RUN apt-get autoremove -y && apt-get clean -y && rm -rf /var/lib/apt/lists/*

# Install uv (latest) using official installer and create isolated venv
RUN wget -qO- https://astral.sh/uv/install.sh | sh \
  && ln -s /root/.local/bin/uv /usr/local/bin/uv \
  && ln -s /root/.local/bin/uvx /usr/local/bin/uvx \
  && uv venv /opt/venv --no-cache-dir

# Use the virtual environment for all subsequent commands
ENV PATH="/opt/venv/bin:${PATH}"

# Install comfy-cli + dependencies needed by it to install ComfyUI
RUN uv pip install --no-cache-dir comfy-cli pip setuptools wheel

# Install ComfyUI
RUN if [ -n "${CUDA_VERSION_FOR_COMFY}" ]; then \
  /usr/bin/yes | comfy --workspace /comfyui install --version "${COMFYUI_VERSION}" --cuda-version "${CUDA_VERSION_FOR_COMFY}" --nvidia; \
  else \
  /usr/bin/yes | comfy --workspace /comfyui install --version "${COMFYUI_VERSION}" --nvidia; \
  fi

# Comfy Analytics opt-out
RUN /usr/bin/yes | comfy tracking disable

# Upgrade PyTorch if needed (for newer CUDA versions)
RUN if [ "$ENABLE_PYTORCH_UPGRADE" = "true" ]; then \
  uv pip install --force-reinstall torch torchvision torchaudio --index-url ${PYTORCH_INDEX_URL}; \
  fi

# Change working directory to ComfyUI
WORKDIR /comfyui

# Support for the network volume
ADD src/extra_model_paths.yaml ./


# Install ComfyUI dependencies

RUN uv pip install torch==2.10.0+cu130 torchvision==0.25.0+cu130 torchaudio==2.10.0+cu130 --index-url https://download.pytorch.org/whl/cu130 \
  && uv pip install -r requirements.txt

RUN uv pip install --no-cache-dir xformers --index-url https://download.pytorch.org/whl/cu130 


# ============================================
# CUDA Architecture Configuration
# ============================================
# Try multiple environment variables that different build systems might use
# Set CUDA architectures for building without GPU (8.9=RTX 40xx (Ada Lovelace), 9.0=H100 (Hopper), 10.0=RTX 50 series (Blackwell))
# TORCH_CUDA_ARCH_LIST: PyTorch/SageAttention format (e.g., "8.9")
# CUDAARCHS: CMake format (e.g., "89")

# PyTorch style (with dot)
ENV TORCH_CUDA_ARCH_LIST="8.9"

# CMake style (without dot) 
ENV CUDAARCHS="89"

# Some packages use these alternatives
ENV CUDA_ARCH="89"
ENV CUDA_ARCHITECTURES="89"

# NUNCHAKU_INSTALL_MODE=ALL: Build for all supported GPU architectures without GPU detection. This builds for all supported GPU architectures (75, 80, 86, 89) without GPU detection
# FAST mode (default) uses torch.cuda.device_count() which fails without GPUs during Docker build
ENV NUNCHAKU_INSTALL_MODE="ALL"
RUN uv pip install git+https://github.com/nunchaku-ai/nunchaku.git@v1.2.1 --no-build-isolation


RUN uv pip install git+https://github.com/thu-ml/SageAttention.git@v2.2.0 --no-build-isolation

# Install Custom Nodes
WORKDIR /comfyui/custom_nodes

# Papcorns Node LoadImageFromUrl
RUN git clone --quiet https://github.com/papcorns/ComfyUI-Papcorns-Node-LoadImageFromUrl
# rgthree-comfy
RUN git clone --quiet https://github.com/rgthree/rgthree-comfy

# nunchaku
RUN git clone --quiet https://github.com/nunchaku-ai/ComfyUI-nunchaku
WORKDIR /comfyui/custom_nodes/ComfyUI-nunchaku
RUN uv pip install -r requirements.txt



# Go back to the root
WORKDIR /

# Install Python runtime dependencies for the handler
RUN uv pip install runpod requests websocket-client

# Add application code and scripts
ADD src/start.sh src/network_volume.py handler.py test_input.json ./
RUN chmod +x /start.sh

# Add script to install custom nodes
COPY scripts/comfy-node-install.sh /usr/local/bin/comfy-node-install
RUN chmod +x /usr/local/bin/comfy-node-install

# Prevent pip from asking for confirmation during uninstall steps in custom nodes
ENV PIP_NO_INPUT=1

# Copy helper script to switch Manager network mode at container start
COPY scripts/comfy-manager-set-mode.sh /usr/local/bin/comfy-manager-set-mode
RUN chmod +x /usr/local/bin/comfy-manager-set-mode

# Set the default command to run when starting the container
CMD ["/start.sh"]

# Stage 2: Download models
FROM base AS downloader

ARG HUGGINGFACE_ACCESS_TOKEN

# Copy the model download script
COPY scripts/download_models.sh /usr/local/bin/download_models
RUN chmod +x /usr/local/bin/download_models

# Execute the script
RUN /usr/local/bin/download_models

# Stage 3: Final image
FROM base AS final

COPY --from=downloader /comfyui/models /comfyui/models