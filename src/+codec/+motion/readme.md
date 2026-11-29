# Motion estimation

- `estimateMotion.m` checks every valid offset and picks the block with the lowest sum of absolute differences (SAD)
- `estimateHalfPel.m` refines the best integer match at neighboring half-pixel positions
- `halfPelReference.m` builds the shared six-tap interpolation grid
- `compensateMotion.m` builds the prediction from the reference frame and the `[dy, dx]` vectors

## Test in MATLAB

Run these commands from the repository root.

```matlab
addpath('tests');

runMotionBenchmark();
runMotionBenchmark(fullfile('data', 'foreman_qcif.y'), 176, 144, 100);
```

The first run uses a synthetic shift. Both methods should report `[0, 4]` pixels with zero prediction error. The second uses the first 100 Foreman frames and compares prediction PSNR, candidate counts, and runtime. Each run saves summary and per-frame CSVs in `results/`.
