# Video Codec

## Folder structure

- `data/` holds the input clips, including Foreman and Akiyo.
- `src/+codec/` holds the encoder and decoder. The `+motion`, `+transform`, `+quantization`, and `+entropy` folders hold the code for each stage.
- `tests/` holds `runCodecEvaluation.m`. Its `private/` folder holds the playback and results helpers.
- `results/` holds the CSV tables and plots from the test, in one folder per clip and frame count.

## Run the test

Open the project folder in MATLAB with Image Processing Toolbox and Communications Toolbox installed. Add the test folder to the MATLAB path once per session.

```matlab
addpath('tests');
```

### Foreman

```matlab
runCodecEvaluation(fullfile('data', 'foreman_qcif.y'), 176, 144, 100);
```

### Akiyo

```matlab
runCodecEvaluation(fullfile('data', 'akiyo_cif_60.y'), 352, 288, 60);
```

### Your own clip

Put an 8-bit raw luminance (`.y`) clip in `data/`. Replace the filename, width, height, and frame count with your clip’s values.

```matlab
runCodecEvaluation(fullfile('data', 'my_clip.y'), 640, 480, 100);
```
