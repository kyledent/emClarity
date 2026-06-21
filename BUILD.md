# Building emClarity

emClarity is a MATLAB + CUDA application. Building it produces a standalone
binary (via the MATLAB Compiler) plus a set of compiled CUDA MEX kernels. End
users then run the binary with the freely available MATLAB Runtime (MCR) — no
MATLAB licence required to *run*, only to *build*.

## Prerequisites

| Component | Needed for | Notes |
|-----------|-----------|-------|
| MATLAB with **MATLAB Compiler** (`mcc`) and **Parallel Computing Toolbox** (`mexcuda`) | Building | A licensed MATLAB install. The Runtime alone cannot build. |
| **CUDA Toolkit** | Compiling the MEX kernels | CUDA 12.x or 13.x. CUDA >= 12.8 is required for Blackwell GPUs (see below). |
| **IMOD** | Running | Provides `newstack`, `tilt`, etc. |
| emC dependency binaries (`emC_ctffind`, `emC_reconstruct3d`, ...) | Packaging / running | Ship in the `bin/deps` folder of a released emClarity binary. |
| NVIDIA GPU + driver | Running | Compute capability >= 7.5 with the default architecture set. |

## GPU architecture support

`mexFiles/mexCompile.m` builds the CUDA kernels for a range of architectures so
one binary runs across current NVIDIA hardware:

| Arch | GPUs |
|------|------|
| `sm_75` | Turing |
| `sm_80` | Ampere (A100) |
| `sm_86` | Ampere (A40 / A6000 / RTX 30xx) |
| `sm_89` | Ada Lovelace |
| `sm_100` | Blackwell (data-centre, B100/B200) |
| `sm_120` | Blackwell (RTX PRO 6000 Blackwell / GeForce 50-series) |
| `compute_120` (PTX) | forward-compatible JIT for newer GPUs |

**CUDA version:** the Blackwell targets (`sm_100`/`sm_120`) require **CUDA
Toolkit >= 12.8**; **CUDA 13.x is recommended**. When building with CUDA 12.4 or
older, restrict the architecture list with `EMC_CUDA_ARCHS`, e.g.

```bash
export EMC_CUDA_ARCHS="-gencode=arch=compute_89,code=sm_89"
```

otherwise `nvcc` will fail with `Unsupported gpu architecture`.

**MATLAB / CUDA compatibility:** `mexcuda` checks the CUDA toolkit version
against the MATLAB release. If your MATLAB rejects a newer toolkit (for example
CUDA 13 on an older MATLAB), point it at the toolkit with `MW_NVCC_PATH` and, if
needed, set `MW_ALLOW_ANY_CUDA=1`, or compile the kernel objects with `nvcc`
directly. The kernels are linked against the **static** CUDA runtime, which
decouples the resulting MEX files from the CUDA libraries MATLAB ships.

## Configuration (environment variables)

The build scripts read all machine-specific settings from the environment, so no
files need editing per machine:

| Variable | Default | Purpose |
|----------|---------|---------|
| `CUDA_HOME` | `/usr/local/cuda` | CUDA toolkit root (set by `module load cuda/...`). |
| `EMC_CUDA_ARCHS` | (built-in list) | Override the nvcc `-gencode` architecture list. |
| `MATLAB_FOR_COMPILING` | `matlab` (on PATH) | MATLAB executable used to compile. |
| `EMC_MCR_ROOT` | `/usr/local/MATLAB/MATLAB_Runtime` | Runtime root baked into the generated run script. |
| `emC_DEPS` | `~/emClarity/emC_dependencies` | Directory of `emC_*` dependency binaries. |
| `EMC_COMPILED_ROOT` | `~/emClarity_builds` | Where the packaged build is staged. |

## Build steps

```bash
# 1. Make the toolchain available (example with environment modules)
module load matlab        # provides `matlab` (with Compiler + PCT) on PATH
module load cuda          # provides nvcc and sets CUDA_HOME

# 2. (optional) point at dependency binaries / runtime if not at defaults
export emC_DEPS=/path/to/emC_dependencies
export EMC_MCR_ROOT=/path/to/MATLAB        # or a MATLAB Runtime install

# 3. Compile the CUDA kernels and the standalone binary
cd testScripts
bash mCompile.sh emClarity.m
```

This first runs `mexCompile` (building the kernels into `mexFiles/compiled/`),
then `mcc -m emClarity.m` to produce the standalone binary and a `run_*` wrapper
script. The packaged result is staged under `EMC_COMPILED_ROOT` and zipped to
`~/tmp` (set `zip_location=NONE` in `mCompile.sh` to skip zipping).

To rebuild only the binary while iterating (skipping the slower kernel build),
set `skipMex=1` near the bottom of `mCompile.sh`.

## Running

```bash
./emClarity_<version> help
```

The generated run script sets `MCR_BASH` from `EMC_MCR_ROOT` at build time; you
can override it at run time by exporting `MCR_BASH` before invoking the script.
