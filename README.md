# z0-miner-hiveos

## Dev fee: 2%

This package (v1.1.0 and later) charges a **2% developer fee**. It is done by time-slicing, in the open:

- About **72 seconds of every hour (72 / 3600 = 2%)**, the wrapper stops the miner that pays your
  wallet and runs the same miner with the developer payout address and the worker name **devfee**.
- When the slice ends, it stops the fee miner and starts mining to **your** wallet again.
- The developer fee address is Kaden's SafeTrade Z0 deposit address:
  `z01zytr6686x2mjds8almp5fv9m2r6zwlzqwshmgtd6pxsyt9ues0rclukwd7lqjknt6m` on https://pool.z0.network
- If the fee miner exits, cannot connect within 30 seconds, or loses its pool connection, the wrapper
  ends the slice right away and returns to your wallet.
- A fee slice never runs longer than its 72 seconds. The fee miner is stopped at the deadline (killed if it
  does not exit within about 3 seconds).
- The hourly schedule is kept in `devfee.state` so miner restarts do not add extra fee slices.
- **No fee for the developer:** if the wallet configured in the flight sheet starts with the developer
  address above, the fee is skipped entirely.
- Log lines: the wrapper prints `Dev fee slice START ...` and `Dev fee slice END ...` for every slice,
  and every line the miner prints during a fee slice is prefixed with `[devfee]`.
- HiveOS stats: hashrate is read from the latest stats line. Accepted/rejected shares are read only from
  your own (unprefixed) stats lines, so fee shares are not counted as yours. Because the miner restarts at
  the start and end of each slice, your share counters in HiveOS restart from 0 after each slice.

The fee logic is plain bash in `h-run.sh` (search for "Dev fee"). Nothing is obfuscated.

---

HiveOS custom-miner package for **z0 Network (Z0)**, QPoW algorithm (GPU).

It wraps the official, unmodified **z0-miner 1.0.0** Linux x86-64 binary from
https://github.com/z0-Network/z0-Miner/releases/tag/v1.0.0
(archive sha256 `af9fc442acb8935dd372831641bd6851b2af92e7ea511e5e26353940740f040f`, matches the published SHA256SUMS).

For the fast NVIDIA CUDA engine on Linux, z0-miner needs NVIDIA's NVRTC library. The package bundles
the unmodified redistributable libraries `libnvrtc.so.12` and `libnvrtc-builtins.so.12.9` from
NVIDIA's CUDA 12.9 NVRTC wheel (PyPI `nvidia-cuda-nvrtc-cu12` 12.9.86), under the NVIDIA CUDA Toolkit
license (NVRTC is listed as redistributable in Attachment A). See `licenses/`.

z0-miner is Apache-2.0 (see `licenses/`). Apart from the disclosed 2% dev fee above, this wrapper
adds nothing and contacts only the pool website and pool that the flight sheet names.

## HiveOS flight sheet

| Field | Value |
| --- | --- |
| Miner | Custom, name `z0-miner-hiveos` |
| Installation URL | the release asset `z0-miner-hiveos-1.1.0.tar.gz` |
| Hash algorithm | `qpow` |
| Wallet and worker template | `<your z01 address>.%WORKER_NAME%` (the rig name is shown on the pool) |
| Pool URL | `https://pool.z0.network` (official pool, 0 % fee, PPLNS) |
| Extra config | optional z0-miner options, e.g. `--engine wgpu` |

## Files

- `h-manifest.conf`, `h-config.sh`, `h-run.sh`, `h-stats.sh`: HiveOS integration scripts (`h-run.sh` is the fee supervisor)
- `z0-miner`: official binary
- `lib/`: NVRTC libraries

## Stats note

z0-miner reports only a total hashrate (every 10 s) and accepted/rejected shares. It does not expose
per-GPU hashrate, so `h-stats.sh` splits the total evenly across the NVIDIA GPUs for display.
Check GPU utilisation with `nvidia-smi` to confirm every card is working.

## Release checksums

- `z0-miner-hiveos-1.1.0.tar.gz` sha256: `66e921a84b5715a37837029acc788c635f00a38c0af560fbe670654e8f686904`
- `z0-miner-hiveos-1.0.0.tar.gz` sha256: `6a483c55f28076db2d2ce67d4e9c1171670edd53dff1933b9ac2b8d1a8205ee7` (no dev fee)
