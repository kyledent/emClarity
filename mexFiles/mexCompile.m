function [] = mexCompile(varargin)
% mexCompile  Compile the emClarity CUDA MEX kernels.
%
%   Builds the GPU kernels (mexCTF, mexFFT, mexXform3d, mexSF3D) used by
%   emClarity. Paths and GPU architectures are resolved from the environment
%   so the same script works across machines and clusters without editing it.
%
%   Environment variables (all optional):
%     CUDA_HOME        Root of the CUDA toolkit (default /usr/local/cuda).
%                      Typically set by `module load cuda/<ver>`.
%     EMC_CUDA_ARCHS   Override the nvcc -gencode list (see below). Use this to
%                      trim or extend the target GPU architectures without
%                      editing this file.
%
%   GPU architecture targets (default set below):
%     sm_75  Turing
%     sm_80  Ampere (A100)
%     sm_86  Ampere (GA10x, e.g. A40/A6000/RTX 30xx)
%     sm_89  Ada Lovelace             <-- primary target
%     sm_100 Blackwell (data-centre, B100/B200)
%     sm_120 Blackwell (RTX PRO 6000 Blackwell / GeForce 50-series)
%     compute_120 (PTX)               forward-compatible JIT for newer GPUs
%
%   NOTE on CUDA version:
%     The Blackwell targets (sm_100/sm_120) require CUDA Toolkit >= 12.8;
%     CUDA 13.x is recommended. If you build with CUDA <= 12.4, either set
%     EMC_CUDA_ARCHS to a list without the Blackwell entries, e.g.
%        export EMC_CUDA_ARCHS="-gencode=arch=compute_89,code=sm_89"
%     or delete the sm_100/sm_120/compute_120 lines below, otherwise nvcc will
%     fail with 'Unsupported gpu architecture compute_100/compute_120'.
%
%   NOTE on MATLAB/mexcuda:
%     mexcuda validates the CUDA toolkit version against the MATLAB release.
%     If your MATLAB rejects a newer CUDA (e.g. CUDA 13 on an older release),
%     point it at the toolkit with MW_NVCC_PATH and, if necessary, allow the
%     newer toolkit with MW_ALLOW_ANY_CUDA=1, or compile the objects with nvcc
%     directly. Static linking of the CUDA runtime (below) decouples the
%     resulting MEX files from the MATLAB-bundled CUDA runtime at load time.

fprintf("\n\nCompile here\n\n");

% --- Resolve paths from the environment (portable; no hard-coded locations) ---
% The mexFiles directory is the folder that contains this function.
mexPATH = fileparts(mfilename('fullpath'));

cuda_home = getenv('CUDA_HOME');
if isempty(cuda_home)
  cuda_home = '/usr/local/cuda';
end
CUDA_LIB = ['-L' cuda_home '/lib64'];   % NOTE: no trailing space (MATLAB option parsing)

fprintf('Using mexPATH   = %s\n', mexPATH);
fprintf('Using CUDA_HOME = %s\n', cuda_home);
fprintf('MW_NVCC_PATH    = %s\n', getenv('MW_NVCC_PATH'));

system(sprintf('mkdir -p %s', mexPATH));

% Shared sources compiled into every kernel.
inc = {'rotation_matrix.cpp','ctf.cu'};
for i = 1:length(inc)
  inc{i} = sprintf('%s/utils/%s',mexPATH,inc{i});
end

if nargin > 0
  mexFILE = varargin;
else
  mexFILE = {'mexCTF','mexFFT','mexXform3d','mexSF3D'};
end

% --- GPU architecture target list ---
arch_override = getenv('EMC_CUDA_ARCHS');
if ~isempty(arch_override)
  gencode = [arch_override ' '];
else
  gencode = [ ...
    '-gencode=arch=compute_75,code=sm_75 ' ...        % Turing
    '-gencode=arch=compute_80,code=sm_80 ' ...        % Ampere A100
    '-gencode=arch=compute_86,code=sm_86 ' ...        % Ampere GA10x
    '-gencode=arch=compute_89,code=sm_89 ' ...        % Ada Lovelace (primary)
    '-gencode=arch=compute_100,code=sm_100 ' ...      % Blackwell data-centre
    '-gencode=arch=compute_120,code=sm_120 ' ...      % Blackwell RTX PRO / GeForce 50
    '-gencode=arch=compute_120,code=compute_120 ' ];  % PTX forward-compat
end

nvccFlags = [ ...
  'NVCCFLAGS= --use_fast_math --default-stream per-thread -m64 ' ...
  '--extra-device-vectorization --expt-relaxed-constexpr -t8 ' ...
  '--restrict -Xptxas --warn-on-spills ' ...
  gencode];

% --- Link options ---
% Static CUDA runtime / cuFFT decouple the MEX files from the MATLAB-bundled
% CUDA libraries (important when building with a newer toolkit than MATLAB
% ships). cuBLAS is not required by these kernels.
mexcuda_opts = { ...
  CUDA_LIB ...
  '-lmwlapack' ...                  % LAPACK (MATLAB-provided)
  '-lcufft_static_nocallback' ...   % cuFFT (static, no callbacks)
  '-lculibos' ...
  '-lcudart_static' ...             % CUDA runtime (static)
  '-ldl' ...
  '-lrt' ...
  nvccFlags ...
  };

disp(mexcuda_opts);

% --- Clean previous build ---
if isfolder(sprintf('%s/compiled',mexPATH))
  system(sprintf('rm -rf %s/compiled/*',mexPATH));
elseif isfile(sprintf('%s/compiled',mexPATH))
  system(sprintf('rm -rf %s/compiled',mexPATH));
end
system(sprintf('mkdir -p %s/compiled',mexPATH));

% --- Compile each kernel ---
for i = 1:length(mexFILE)
  mexcuda( mexcuda_opts{:}, sprintf('%s/%s.cu',mexPATH,mexFILE{i}), inc{1}, inc{2});
  system(sprintf('mv %s.mexa64 %s/compiled',mexFILE{i}, mexPATH));
end
end
