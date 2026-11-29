function results = runCodecDemo(frameCount)
%Compare and play back both reconstructions from the same Foreman clip

arguments
    frameCount = 60
end

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot, 'src'));
clip = fullfile(repoRoot, 'data', 'foreman_qcif.y');
width = 176;
height = 144;
quality = 50;

%Read the original luma frames for playback and PSNR
fid = fopen(clip, 'rb');
samples = fread(fid, width * height * frameCount, '*uint8');
fclose(fid);
original = permute(reshape(samples, width, height, frameCount), [2 1 3]);

names = ["Full Search"; "HalfPel + RDOQ"];
estimators = {@codec.motion.estimateMotion, @codec.motion.estimateHalfPel};
rdoStrengths = [0 0.15];
groupSize = 20;

outputRoot = tempname;
mkdir(outputRoot);
cleanup = onCleanup(@() rmdir(outputRoot, 's'));
decoded = cell(1, numel(names));
bitsPerPixel = zeros(numel(names), 1);
psnrDb = zeros(numel(names), 1);
exactDecode = false(numel(names), 1);

fprintf('Foreman QCIF | %d frames | Q%d\n', frameCount, quality);
for method = 1:numel(names)
    fprintf('Encoding and decoding %s\n', char(names(method)));
    folder = fullfile(outputRoot, sprintf('run_%d', method));

    %Encode and decode each configuration from its own saved files
    [stats, encoderFrames] = codec.encodeVideo(clip, width, height, ...
        frameCount, folder, quality, estimators{method}, groupSize, rdoStrengths(method));
    decoded{method} = codec.decodeVideo(folder);

    %Measure decoded quality against the original and check decoder agreement
    err = double(original) - double(decoded{method});
    bitsPerPixel(method) = stats.Bits / numel(original);
    psnrDb(method) = 10 * log10(255^2 / mean(err.^2, 'all'));
    exactDecode(method) = isequal(encoderFrames, decoded{method});
end

results = table(names, bitsPerPixel, psnrDb, exactDecode, 'VariableNames', ...
    {'Method', 'BitsPerPixel', 'DecodedPSNRdB', 'EncoderDecoderMatch'});
disp(results);
playComparison(original, decoded, results, quality);
end

function playComparison(original, decoded, results, quality)
%Show the same frame from all three clips with a shared luminance scale

clips = [{original}, decoded];
labels = ["Original"; results.Method];
details = [""; compose('%.4f bpp | %.2f dB', ...
    results.BitsPerPixel, results.DecodedPSNRdB)];
frameCount = size(original, 3);

fig = figure('Name', 'Codec demo', 'NumberTitle', 'off', ...
    'Color', 'white', 'Position', [100 100 1120 460]);
colormap(fig, gray(256));

%Reserve separate bands for the title, panel labels, metrics, and images
labelStyle = {'FitBoxToText', 'off', 'EdgeColor', 'none', 'Margin', 0, ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
    'Interpreter', 'none'};
annotation(fig, 'textbox', [0.02 0.90 0.96 0.08], labelStyle{:}, ...
    'String', sprintf('Foreman QCIF | Q%d | %d frames', quality, frameCount), ...
    'FontSize', 16, 'FontWeight', 'bold');

views = gobjects(1, numel(clips));
panelLeft = [0.03 0.3525 0.675];
panelWidth = 0.295;
for panel = 1:numel(clips)
    left = panelLeft(panel);
    annotation(fig, 'textbox', [left 0.815 panelWidth 0.06], labelStyle{:}, ...
        'String', char(labels(panel)), 'FontSize', 13, 'FontWeight', 'bold');
    annotation(fig, 'textbox', [left 0.755 panelWidth 0.05], labelStyle{:}, ...
        'String', char(details(panel)), 'FontSize', 11);

    ax = axes(fig, 'Position', [left 0.075 panelWidth 0.66]);
    views(panel) = imagesc(ax, clips{panel}(:, :, 1), [0 255]);
    axis(ax, 'image');
    axis(ax, 'off');
end

%Replay at 12 frames per second so the reconstruction is easy to follow
for replay = 1:2
    for frameIndex = 1:frameCount
        if ~isgraphics(fig)
            return
        end
        for panel = 1:numel(clips)
            views(panel).CData = clips{panel}(:, :, frameIndex);
        end
        drawnow;
        pause(1 / 12);
    end
end
end
