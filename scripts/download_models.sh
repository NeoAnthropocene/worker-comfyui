#!/bin/bash

# Set model type from build argument
MODEL_TYPE=${MODEL_TYPE:-base}

# Define paths
MODEL_DIR="/comfyui/models"

# Create directories
mkdir -p ${MODEL_DIR}/checkpoints
mkdir -p ${MODEL_DIR}/vae
mkdir -p ${MODEL_DIR}/unet
mkdir -p ${MODEL_DIR}/clip
mkdir -p ${MODEL_DIR}/text_encoders
mkdir -p ${MODEL_DIR}/diffusion_models
mkdir -p ${MODEL_DIR}/model_patches

# Download models based on model type
case $MODEL_TYPE in
  sdxl)
    wget -q -O ${MODEL_DIR}/checkpoints/sd_xl_base_1.0.safetensors https://huggingface.co/stabilityai/stable-diffusion-xl-base-1.0/resolve/main/sd_xl_base_1.0.safetensors
    ;;
  flux1-dev)
    wget -q --header="Authorization: Bearer $HUGGINGFACE_ACCESS_TOKEN" -O ${MODEL_DIR}/unet/flux1-dev.safetensors https://huggingface.co/black-forest-labs/FLUX.1-dev/resolve/main/flux1-dev.safetensors
    wget -q -O ${MODEL_DIR}/clip/clip_l.safetensors https://huggingface.co/comfyanonymous/flux_text_encoders/resolve/main/clip_l.safetensors
    wget -q -O ${MODEL_DIR}/clip/t5xxl_fp8_e4m3fn.safetensors https://huggingface.co/comfyanonymous/flux_text_encoders/resolve/main/t5xxl_fp8_e4m3fn.safetensors
    wget -q --header="Authorization: Bearer $HUGGINGFACE_ACCESS_TOKEN" -O ${MODEL_DIR}/vae/ae.safetensors https://huggingface.co/black-forest-labs/FLUX.1-dev/resolve/main/ae.safetensors
    ;;
  flux1-dev-fp8)
    wget -q -O ${MODEL_DIR}/checkpoints/flux1-dev-fp8.safetensors https://huggingface.co/Comfy-Org/flux1-dev/resolve/main/flux1-dev-fp8.safetensors
    ;;
  z-image-turbo)
    wget -q -O ${MODEL_DIR}/text_encoders/qwen_3_4b.safetensors https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/text_encoders/qwen_3_4b.safetensors
    wget -q -O ${MODEL_DIR}/diffusion_models/z_image_turbo_bf16.safetensors https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/diffusion_models/z_image_turbo_bf16.safetensors
    wget -q -O ${MODEL_DIR}/vae/ae.safetensors https://huggingface.co/Comfy-Org/z_image_turbo/resolve/main/split_files/vae/ae.safetensors
    wget -q -O ${MODEL_DIR}/model_patches/Z-Image-Turbo-Fun-Controlnet-Union.safetensors https://huggingface.co/alibaba-pai/Z-Image-Turbo-Fun-Controlnet-Union/resolve/main/Z-Image-Turbo-Fun-Controlnet-Union.safetensors
    ;;
  base)
    # No models are downloaded for the base case
    echo "Base model selected. No models will be downloaded."
    ;;
  *)
    echo "Model type $MODEL_TYPE not supported."
    exit 1
    ;;
esac

# Copy models from stage 2 to the final image
COPY --from=downloader /comfyui/models /comfyui/models