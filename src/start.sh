#!/usr/bin/env bash

# Use libtcmalloc for better memory management
TCMALLOC="$(ldconfig -p | grep -Po "libtcmalloc.so.\d" | head -n 1)"
export LD_PRELOAD="${TCMALLOC}"

# Ensure ComfyUI-Manager runs in offline network mode inside the container
comfy-manager-set-mode offline || echo "worker-comfyui - Could not set ComfyUI-Manager network_mode" >&2

echo "worker-comfyui: Starting ComfyUI"

# Allow operators to tweak verbosity; default is DEBUG.
: "${COMFY_LOG_LEVEL:=DEBUG}"

# Build dynamic ComfyUI arguments
COMFY_ARGS="--disable-auto-launch --disable-metadata"

# Enable SageAttention if configured (default: false)
if [ "${USE_SAGE_ATTENTION:-false}" == "true" ]; then
    COMFY_ARGS="${COMFY_ARGS} --use-sage-attention"
    echo "worker-comfyui: SageAttention enabled"
fi

# Allow additional custom arguments via environment variable
if [ -n "${COMFY_EXTRA_ARGS}" ]; then
    COMFY_ARGS="${COMFY_ARGS} ${COMFY_EXTRA_ARGS}"
    echo "worker-comfyui: Extra args: ${COMFY_EXTRA_ARGS}"
fi

# Serve the API and don't shutdown the container
if [ "$SERVE_API_LOCALLY" == "true" ]; then
    python -u /comfyui/main.py ${COMFY_ARGS} --listen --verbose "${COMFY_LOG_LEVEL}" --log-stdout &

    echo "worker-comfyui: Starting RunPod Handler"
    python -u /handler.py --rp_serve_api --rp_api_host=0.0.0.0
else
    python -u /comfyui/main.py ${COMFY_ARGS} --verbose "${COMFY_LOG_LEVEL}" --log-stdout &

    echo "worker-comfyui: Starting RunPod Handler"
    python -u /handler.py
fi