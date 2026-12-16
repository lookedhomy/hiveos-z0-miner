#!/usr/bin/env bash
# HiveOS stats for z0-miner-hiveos.
# z0-miner prints only a TOTAL hashrate every 10 s, e.g. (with log timestamp prefix):
#   "2026-... INFO 1.23 GH/s (avg 1.20 GH/s, up 60s) | shares sent 10 ok 10 bad 0 | quantus blocks 0 | z0 blocks 0"
# It exposes no per-GPU hashrate, so the total is split evenly across the NVIDIA GPUs for the
# per-GPU display; check nvidia-smi utilisation to confirm every GPU is working.
#
# Dev fee (v1.1.0): during a dev fee slice the wrapper prefixes the miner's output with "[devfee] ".
# Hashrate is read from the latest stats line (user or fee, the GPUs are hashing either way).
# Accepted/rejected shares are read only from the user's own stats lines, so fee shares are not
# counted as the user's shares. With the 2% fee the miner restarts when a slice starts and ends,
# so the user's share counters restart from 0 after each slice.

khs=0
stats='{"hs":[],"hs_units":"khs","temp":[],"fan":[],"uptime":0,"ar":[0,0],"algo":"qpow","ver":"1.1.0"}'

MINER_DIR="${Z0_MINER_DIR:-/hive/miners/custom/z0-miner-hiveos}"
[[ -f "$MINER_DIR/h-manifest.conf" ]] && source "$MINER_DIR/h-manifest.conf"
LOG="${Z0_LOG:-${CUSTOM_LOG_BASENAME:-/var/log/miner/z0-miner-hiveos/z0-miner}.log}"

parse_line() {  # sets val unit up ok bad
    read -r val unit up ok bad < <(echo "$1" | awk '{
        for (i = 1; i < NF; i++) if ($(i+1) ~ /^[KMGT]?H\/s$/ && $(i) ~ /^[0-9.]+$/) { v=$(i); u=$(i+1); break }
        up=ok=bad=0
        for (i = 1; i <= NF; i++) {
            if ($i == "up") { up=$(i+1); sub(/s\).*/, "", up) }
            if ($i == "ok") ok=$(i+1)
            if ($i == "bad") bad=$(i+1)
        }
        print v, u, up, ok, bad
    }')
}

if [[ -f "$LOG" ]]; then
    all=$(tail -n 600 "$LOG" | sed -E 's/\x1b\[[0-9;]*m//g' | grep -E '[0-9.]+ [KMGT]?H/s \(avg .*, up [0-9]+s\) \| shares sent')
    line=$(echo "$all" | grep -v '^$' | tail -n 1)
    userline=$(echo "$all" | grep -v '^\[devfee\] ' | grep -v '^$' | tail -n 1)
    if [[ -n "$line" ]]; then
        parse_line "$line"
        case "$unit" in
            TH/s) hs=$(awk -v v="$val" 'BEGIN{printf "%.0f", v*1e12}') ;;
            GH/s) hs=$(awk -v v="$val" 'BEGIN{printf "%.0f", v*1e9}') ;;
            MH/s) hs=$(awk -v v="$val" 'BEGIN{printf "%.0f", v*1e6}') ;;
            KH/s) hs=$(awk -v v="$val" 'BEGIN{printf "%.0f", v*1e3}') ;;
            *)    hs=$(awk -v v="$val" 'BEGIN{printf "%.0f", v}') ;;
        esac
        u_up=0; u_ok=0; u_bad=0
        if [[ -n "$userline" ]]; then
            parse_line "$userline"
            u_up=$up; u_ok=$ok; u_bad=$bad
        fi
        khs=$(awk -v h="$hs" 'BEGIN{printf "%.3f", h/1000}')
        n=$(nvidia-smi -L 2>/dev/null | grep -c '^GPU ')
        [[ -z "$n" || "$n" -lt 1 ]] && n=1
        per=$(awk -v h="$hs" -v n="$n" 'BEGIN{printf "%.0f", h/n}')
        hsarr=$(for ((i=0;i<n;i++)); do printf "%s," "$per"; done | sed 's/,$//')
        temps=$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | tr -d ' ' | paste -sd, -)
        fans=$(nvidia-smi --query-gpu=fan.speed --format=csv,noheader,nounits 2>/dev/null | tr -d ' ' | sed 's/\[N\/A\]/0/' | paste -sd, -)
        stats=$(printf '{"hs":[%s],"hs_units":"hs","temp":[%s],"fan":[%s],"uptime":%s,"ar":[%s,%s],"algo":"qpow","ver":"1.1.0"}' \
            "$hsarr" "$temps" "$fans" "${u_up:-0}" "${u_ok:-0}" "${u_bad:-0}")
    fi
fi
