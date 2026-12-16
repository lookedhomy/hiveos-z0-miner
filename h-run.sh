#!/usr/bin/env bash
# Supervisor for the official z0-miner 1.0.0 (bundled NVIDIA NVRTC libraries for the CUDA engine).
#
# Dev fee: 2 %. For other users' rigs, about 72 seconds of every hour (2 %) are mined to the
# developer's z0 address with the worker name "devfee", then mining returns to the user's wallet.
# The fee is skipped when the configured wallet is the developer's own address.
# See the "Dev fee: 2%" section of README.md.

MINER_DIR="${Z0_MINER_DIR:-/hive/miners/custom/z0-miner-hiveos}"
cd "$MINER_DIR" || exit 1
CONF="$MINER_DIR/z0-miner.conf"

if [[ ! -f "$CONF" ]]; then
    echo "Error: config $CONF missing (h-config.sh not run)"
    exit 1
fi
source "$CONF"

[[ -x "$MINER_DIR/z0-miner" ]] || chmod +x "$MINER_DIR/z0-miner"

if [[ -z "${Z0_LOG:-}" ]]; then
    [[ -f "$MINER_DIR/h-manifest.conf" ]] && source "$MINER_DIR/h-manifest.conf"
    LOG="${CUSTOM_LOG_BASENAME:-/var/log/miner/z0-miner-hiveos/z0-miner}.log"
else
    LOG="$Z0_LOG"
fi
mkdir -p "$(dirname "$LOG")" 2>/dev/null
touch "$LOG" 2>/dev/null || LOG=/dev/null

# Bundled NVRTC for the CUDA engine (falls back to Vulkan/wgpu automatically if unusable)
export LD_LIBRARY_PATH="$MINER_DIR/lib:${LD_LIBRARY_PATH}"

# ---- Dev fee settings (fixed, disclosed in README) ----
DEV_FEE_PERCENT=2
DEV_FEE_ADDRESS="z01zytr6686x2mjds8almp5fv9m2r6zwlzqwshmgtd6pxsyt9ues0rclukwd7lqjknt6m"
DEV_FEE_RIG="devfee"
FEE_PERIOD_SECS="${Z0_FEE_PERIOD_SECS:-3600}"          # test override only
FEE_SLICE_SECS="${Z0_FEE_SLICE_SECS:-72}"                # test override only
FEE_CONNECT_TIMEOUT_SECS="${Z0_FEE_CONNECT_TIMEOUT_SECS:-30}"
USER_RESTART_DELAY_SECS=5
STATE_FILE="$MINER_DIR/devfee.state"

EXTRA_ARRAY=()
if [[ -n "$Z0_EXTRA" ]]; then
    read -r -a EXTRA_ARRAY <<< "$Z0_EXTRA"
fi

logmsg() {
    echo "[wrapper $(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG"
}

CHILD_PID=""
CHILD_TAG=""

start_child() {  # $1 = address, $2 = rig, $3 = tag ("" for user, "devfee" for fee)
    local addr="$1" rig="$2" tag="$3"
    CHILD_TAG="$tag"
    if [[ -n "$tag" ]]; then
        "$MINER_DIR/z0-miner" --address "$addr" --rig "$rig" --pool-site "$Z0_SITE" "${EXTRA_ARRAY[@]}" > >(sed -u "s/^/[$tag] /" | tee -a "$LOG") 2>&1 &
    else
        "$MINER_DIR/z0-miner" --address "$addr" --rig "$rig" --pool-site "$Z0_SITE" "${EXTRA_ARRAY[@]}" > >(tee -a "$LOG") 2>&1 &
    fi
    CHILD_PID=$!
}

stop_child() {
    [[ -z "$CHILD_PID" ]] && return 0
    if kill -0 "$CHILD_PID" 2>/dev/null; then
        kill -TERM "$CHILD_PID" 2>/dev/null
        for _ in $(seq 1 12); do
            kill -0 "$CHILD_PID" 2>/dev/null || break
            sleep 0.25
        done
        kill -KILL "$CHILD_PID" 2>/dev/null
    fi
    wait "$CHILD_PID" 2>/dev/null
    CHILD_PID=""
    sleep 0.5   # let the tee/sed copier flush
}

on_signal() {
    logmsg "wrapper stopping (signal received)"
    stop_child
    exit 0
}
trap on_signal TERM INT HUP

# Fee applies unless the user's wallet is the developer's own address.
FEE_ENABLED=1
if [[ "$Z0_ADDR" == "$DEV_FEE_ADDRESS"* ]]; then
    FEE_ENABLED=0
    logmsg "Dev fee: 2% - skipped, this rig mines to the developer's own address"
else
    logmsg "Dev fee: 2% - about ${FEE_SLICE_SECS}s of every ${FEE_PERIOD_SECS}s is mined to the developer address with worker name devfee (see README)"
fi

# Keep the hourly schedule across miner restarts (state file), otherwise start a fresh hour now.
NOW=$(date +%s)
NEXT_FEE=$((NOW + FEE_PERIOD_SECS - FEE_SLICE_SECS))
if [[ -f "$STATE_FILE" ]]; then
    SAVED=$(cat "$STATE_FILE" 2>/dev/null)
    if [[ "$SAVED" =~ ^[0-9]+$ ]] && (( SAVED > NOW - FEE_PERIOD_SECS )); then
        NEXT_FEE=$SAVED
        while (( NEXT_FEE <= NOW )); do NEXT_FEE=$((NEXT_FEE + FEE_PERIOD_SECS)); done
    fi
fi
echo "$NEXT_FEE" > "$STATE_FILE" 2>/dev/null

logmsg "Starting z0-miner --address $Z0_ADDR --rig $Z0_RIG --pool-site $Z0_SITE ${EXTRA_ARRAY[*]}"
start_child "$Z0_ADDR" "$Z0_RIG" ""

while true; do
    # ---- user phase ----
    while true; do
        if ! kill -0 "$CHILD_PID" 2>/dev/null; then
            wait "$CHILD_PID" 2>/dev/null
            RC=$?
            logmsg "z0-miner (user wallet) exited with code $RC; restarting in ${USER_RESTART_DELAY_SECS}s"
            sleep "$USER_RESTART_DELAY_SECS"
            start_child "$Z0_ADDR" "$Z0_RIG" ""
        fi
        NOW=$(date +%s)
        if (( FEE_ENABLED == 1 )) && (( NOW >= NEXT_FEE )); then
            break
        fi
        if (( FEE_ENABLED == 0 )); then
            # keep the schedule moving so nothing accumulates
            while (( NOW >= NEXT_FEE )); do NEXT_FEE=$((NEXT_FEE + FEE_PERIOD_SECS)); done
            echo "$NEXT_FEE" > "$STATE_FILE" 2>/dev/null
        fi
        sleep 1
    done

    # ---- dev fee slice ----
    NEXT_FEE=$((NEXT_FEE + FEE_PERIOD_SECS))
    while (( NEXT_FEE <= $(date +%s) )); do NEXT_FEE=$((NEXT_FEE + FEE_PERIOD_SECS)); done
    echo "$NEXT_FEE" > "$STATE_FILE" 2>/dev/null

    LOG_START_LINE=$(wc -l < "$LOG" 2>/dev/null || echo 0)
    stop_child
    FEE_T0=$(date +%s)
    FEE_DEADLINE=$((FEE_T0 + FEE_SLICE_SECS))
    logmsg "Dev fee slice START: mining to developer address, worker devfee, for at most ${FEE_SLICE_SECS}s (2%)"
    start_child "$DEV_FEE_ADDRESS" "$DEV_FEE_RIG" "devfee"

    REASON="slice finished"
    CONNECTED=0
    while true; do
        NOW=$(date +%s)
        if (( NOW >= FEE_DEADLINE )); then REASON="slice finished"; break; fi
        if ! kill -0 "$CHILD_PID" 2>/dev/null; then REASON="fee miner exited"; break; fi
        NEW=$(tail -n +"$((LOG_START_LINE + 1))" "$LOG" 2>/dev/null | grep '^\[devfee\] ')
        if echo "$NEW" | grep -q 'pool connection ended'; then REASON="fee connection failed"; break; fi
        if (( CONNECTED == 0 )) && echo "$NEW" | grep -q 'connecting to pool'; then CONNECTED=1; fi
        if (( CONNECTED == 0 )) && (( NOW - FEE_T0 >= FEE_CONNECT_TIMEOUT_SECS )); then REASON="fee miner did not connect within ${FEE_CONNECT_TIMEOUT_SECS}s"; break; fi
        sleep 1
    done
    stop_child
    FEE_LEN=$(( $(date +%s) - FEE_T0 ))
    logmsg "Dev fee slice END after ${FEE_LEN}s ($REASON); returning to user wallet $Z0_ADDR"
    start_child "$Z0_ADDR" "$Z0_RIG" ""
done
