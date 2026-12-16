# z0-miner-hiveos

HiveOS custom-miner package for **z0 Network (Z0)**, QPoW algorithm (GPU).

It wraps the official, unmodified **z0-miner 1.0.0** Linux x86-64 binary from
https://github.com/z0-Network/z0-Miner/releases/tag/v1.0.0
(archive sha256 `af9fc442acb8935dd372831641bd6851b2af92e7ea511e5e26353940740f040f`, matches the published SHA256SUMS).

For the fast NVIDIA CUDA engine on Linux, z0-miner needs NVIDIA's NVRTC library. The package bundles
the unmodified redistributable libraries `libnvrtc.so.12` and `libnvrtc-builtins.so.12.9` from
NVIDIA's CUDA 12.9 NVRTC wheel (PyPI `nvidia-cuda-nvrtc-cu12` 12.9.86), under the NVIDIA CUDA Toolkit
license (NVRTC is listed as redistributable in Attachment A). See `licenses/`.

z0-miner is Apache-2.0 (see `licenses/`). This wrapper adds no fees and contacts only the pool website
and pool that the flight sheet names.

## HiveOS flight sheet

| Field | Value |
| --- | --- |
| Miner | Custom, name `z0-miner-hiveos` |
| Installation URL | the release asset `z0-miner-hiveos-1.0.0.tar.gz` |
| Hash algorithm | `qpow` |
| Wallet and worker template | `<your z01 address>.%WORKER_NAME%` (the rig name is shown on the pool) |
| Pool URL | `https://pool.z0.network` (official pool, 0 % fee, PPLNS) |
| Extra config | optional z0-miner options, e.g. `--engine wgpu` |

## Files

- `h-manifest.conf`, `h-config.sh`, `h-run.sh`, `h-stats.sh`: HiveOS integration scripts
- `z0-miner`: official binary
- `lib/`: NVRTC libraries

## Stats note

z0-miner reports only a total hashrate (every 10 s) and accepted/rejected shares. It does not expose
per-GPU hashrate, so `h-stats.sh` splits the total evenly across the NVIDIA GPUs for display.
Check GPU utilisation with `nvidia-smi` to confirm every card is working.

## Release checksum

`z0-miner-hiveos-1.0.0.tar.gz` sha256: `6a483c55f28076db2d2ce67d4e9c1171670edd53dff1933b9ac2b8d1a8205ee7`
