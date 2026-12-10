# Video Codec

## Test the final codec

Our final codec is **HalfPel + RDOQ**. From the project folder, run this in MATLAB with Image Processing Toolbox and Communications Toolbox installed.

```matlab
addpath('tests');
runCodecEvaluation(fullfile('data', 'foreman_qcif.y'), 176, 144, 100, false, Mode="final");
```

This tests 100 Foreman frames at Q50 and saves the results in `results/foreman_qcif-100-frames-final/`.

### Test another clip

Put a raw 8-bit luminance (`.y`) clip in `data/`. In the example below, replace the filename, width, height, and frame count with your clip’s values.

```matlab
addpath('tests');
filename = fullfile('data', 'my_clip.y');  % Input filename
width = 640;                             % Frame width in pixels
height = 480;                            % Frame height in pixels
frameCount = 100;                        % Number of frames to encode

runCodecEvaluation(filename, width, height, frameCount, false, Mode="final");
```

## Folder structure

- `data/` holds the input clips, including Foreman and Akiyo.
- `src/+codec/` holds the encoder and decoder. The `+motion`, `+transform`, `+quantization`, and `+entropy` folders hold the code for each stage.
- `tests/` holds `runCodecEvaluation.m`. Its `private/` folder holds the playback and results helpers.
- `results/` holds the benchmark CSV tables and plots, in one folder per clip and frame count.

## Reproduce the report comparisons

By default, `runCodecEvaluation` compares all four configurations for the report.

```matlab
addpath('tests');
runCodecEvaluation(fullfile('data', 'foreman_qcif.y'), 176, 144, 100);
runCodecEvaluation(fullfile('data', 'akiyo_cif_60.y'), 352, 288, 60);
```

To compare the four configurations on your own clip, pass its file path, dimensions, and frame count.

```matlab
runCodecEvaluation(fullfile('data', 'my_clip.y'), 640, 480, 100);
```
