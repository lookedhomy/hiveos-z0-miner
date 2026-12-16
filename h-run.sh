#!/usr/bin/env bash
# Runs the official z0-miner 1.0.0 with the bundled NVIDIA NVRTC libraries (CUDA engine).

MINER_DIR=/hive/miners/custom/z0-miner-hiveos
cd "$MINER_DIR" || exit 1
CONF="$MINER_DIR/z0-miner.conf"

if [[ ! -f "$CONF" ]]; then
    echo "Error: config $CONF missing (h-config.sh not run)"
    exit 1
fi
source "$CONF"

[[ -x "$MINER_DIR/z0-miner" ]] || chmod +x "$MINER_DIR/z0-miner"

[[ -f "$MINER_DIR/h-manifest.conf" ]] && source "$MINER_DIR/h-manifest.conf"
LOG="${CUSTOM_LOG_BASENAME:-/var/log/miner/z0-miner-hiveos/z0-miner}.log"
mkdir -p "$(dirname "$LOG")" 2>/dev/null

# Bundled NVRTC for the CUDA engine (falls back to Vulkan/wgpu automatically if unusable)
export LD_LIBRARY_PATH="$MINER_DIR/lib:${LD_LIBRARY_PATH}"

ARGS=(--address "$Z0_ADDR" --rig "$Z0_RIG" --pool-site "$Z0_SITE")
if [[ -n "$Z0_EXTRA" ]]; then
    read -r -a EXTRA_ARRAY <<< "$Z0_EXTRA"
    ARGS+=("${EXTRA_ARRAY[@]}")
fi

echo "Starting z0-miner ${ARGS[*]}"
if touch "$LOG" 2>/dev/null; then
    "$MINER_DIR/z0-miner" "${ARGS[@]}" 2>&1 | tee -a "$LOG"
    exit "${PIPESTATUS[0]}"
fi
exec "$MINER_DIR/z0-miner" "${ARGS[@]}"
