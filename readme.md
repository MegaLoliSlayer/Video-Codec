# Video Codec

The baseline uses integer Full Search and uniform quantization. The optimized codec refines the motion vectors to half-pixel precision and uses rate-distortion optimized quantization (RDOQ) for P-frame residuals.

## Where things go

- `data/` holds the raw luminance clips we test with, including `foreman_qcif.y`
- `tests/` holds the MATLAB scripts we use to run tests and benchmarks
- `results/` holds benchmark tables and plots
- `src/+codec/` holds the codec code
  - `+motion/` has integer Full Search, half-pixel refinement, and motion compensation
  - `+transform/` is for the forward and inverse 8 × 8 DCT
  - `+quantization/` holds the uniform quantizer, RDOQ, and coefficient reconstruction
  - `+entropy/` is for the arithmetic encoder and decoder

## Run the video benchmark

Run this from the repository root in MATLAB.

```matlab
addpath('tests');
runVideoBenchmark(fullfile('data', 'foreman_qcif.y'), 176, 144, 100, [10 30 50 70 90]);
```

The benchmark reports bitrate, decoded PSNR, encoding time, and BD-rate for HalfPel with RDOQ against the Full Search baseline. This run saves
`foreman_qcif-100-frames-benchmark.csv` and `foreman_qcif-100-frames-rate-distortion.png` in `results/`.
