function results = runVideoBenchmark(clipFile, width, height, frameCount, qualities)
%Compare Full Search with uniform quantization against HalfPel with RDOQ

arguments
    clipFile = fullfile('data', 'foreman_qcif.y')
    width = 176
    height = 144
    frameCount = 3
    qualities = 30
end

repoRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repoRoot, 'src'));
inputFile = fullfile(repoRoot, clipFile);

fid = fopen(inputFile, 'rb');
samples = fread(fid, width * height * frameCount, '*uint8');
fclose(fid);
original = permute(reshape(samples, width, height, frameCount), [2 1 3]);

scratch = tempname;
mkdir(scratch);
cleanup = onCleanup(@() rmdir(scratch, 's'));

checkHalfPelPrediction();
methods = {@codec.motion.estimateMotion, @codec.motion.estimateHalfPel};
names = ["FullSearch"; "HalfPel+RDOQ"];
rdoStrengths = [0 0.15];
groupSize = 20;
n = numel(methods) * numel(qualities);

methodColumn = repelem(names, numel(qualities));
qualityColumn = repmat(qualities(:), numel(methods), 1);
bits = zeros(n, 1);
psnrDb = zeros(n, 1);
encodeSeconds = zeros(n, 1);
candidates = zeros(n, 1);
framesMatch = false(n, 1);

row = 0;
for method = 1:numel(methods)
    for quality = qualities(:).'
        row = row + 1;
        folder = fullfile(scratch, sprintf('run_%d', row));
        fprintf('%s Q%d\n', char(names(method)), quality);

        [stats, encoderFrames] = codec.encodeVideo(inputFile, width, height, ...
            frameCount, folder, quality, methods{method}, groupSize, rdoStrengths(method));
        decodedFrames = codec.decodeVideo(folder);

        err = double(original) - double(decodedFrames);
        bits(row) = stats.Bits;
        psnrDb(row) = 10 * log10(255^2 / mean(err.^2, 'all'));
        encodeSeconds(row) = stats.EncodeSeconds;
        candidates(row) = stats.Candidates;
        framesMatch(row) = isequal(encoderFrames, decodedFrames);
    end
end

results = table(methodColumn, qualityColumn, bits, bits / numel(original), ...
    psnrDb, encodeSeconds, candidates, framesMatch, ...
    'VariableNames', {'Method', 'Quality', 'TotalBits', 'BitsPerPixel', ...
    'DecodedPSNRdB', 'EncodeSeconds', 'MotionCandidates', 'EncoderDecoderMatch'});

disp(results);
[~, name] = fileparts(clipFile);
name = regexprep(char(name), sprintf('^(.+)_%d$', frameCount), '$1');
resultStem = sprintf('%s-%d-frames', name, frameCount);
resultPath = fullfile(repoRoot, 'results', resultStem);
csvFile = [resultPath '-benchmark.csv'];
writetable(results, csvFile);
fprintf('Saved benchmark results to %s\n', csvFile);
plotRateDistortion(results, names, name, frameCount, [resultPath '-rate-distortion.png']);

end

function checkHalfPelPrediction()
%Translate one block by half a pixel on a horizontal luminance ramp
reference = repmat(uint8(16:2:78), 32, 1);
current = reference;
current(1:16, 1:16) = current(1:16, 1:16) + 1;
vectors = codec.motion.estimateHalfPel(current, reference, 16, 2);
assert(isequal(reshape(vectors(1, 1, :), 1, 2), [0 1]), ...
    'Expected a half-pixel horizontal match for the first block.');
predicted = codec.motion.compensateMotion(reference, vectors, 16, 2);
assert(isequal(predicted, current), 'Half-pixel compensation did not reproduce the ramp.');
end

function plotRateDistortion(results, names, clipName, frameCount, outputFile)
%Use the same cubic log-rate fits for the graph and BD-rate calculation
valid = isfinite(results.DecodedPSNRdB) & isfinite(results.BitsPerPixel) ...
    & results.BitsPerPixel > 0;
reference = results(valid & results.Method == names(1), :);
candidate = results(valid & results.Method == names(2), :);
psnrCenter = mean(results.DecodedPSNRdB(valid));

%Keep the graph open in MATLAB Desktop and close it after batch exports
showFigure = usejava('desktop');
fig = figure('Visible', 'off', 'Color', 'white', 'Position', [100 100 1050 660]);
if ~showFigure
    closeFigure = onCleanup(@() close(fig));
end
ax = axes(fig, 'XScale', 'log', 'FontSize', 12, 'Box', 'off');
hold(ax, 'on');
grid(ax, 'on');
ax.XMinorGrid = 'off';

%Label the log axis in decimal bits per pixel
if any(valid)
    rates = results.BitsPerPixel(valid);
    rateLimits = [min(rates) / 1.12, max(rates) * 1.12];
    xlim(ax, rateLimits);
    decades = 10 .^ (floor(log10(rateLimits(1))):ceil(log10(rateLimits(2))));
    ticks = sort(reshape([1; 2; 5] * decades, 1, []));
    ticks = ticks(ticks >= rateLimits(1) & ticks <= rateLimits(2));
    if numel(ticks) >= 2
        xticks(ax, ticks);
    end
    xtickformat(ax, '%.3g');
end

referenceFit = plotCurve(ax, reference, psnrCenter, 'Full Search', ...
    [0.04 0.32 0.64], 'o', '--');
candidateFit = plotCurve(ax, candidate, psnrCenter, 'HalfPel + RDOQ', ...
    [0.70 0.27 0.03], 's', '-');

details = sprintf('%d frames', frameCount);
if ~isempty(referenceFit) && ~isempty(candidateFit)
    %Compare average log bitrate only where both curves have measured support
    low = max(min(reference.DecodedPSNRdB), min(candidate.DecodedPSNRdB));
    high = min(max(reference.DecodedPSNRdB), max(candidate.DecodedPSNRdB));
    if high > low
        integral = polyint(candidateFit - referenceFit);
        average = diff(polyval(integral, [low high] - psnrCenter)) / (high - low);
        bdRate = 100 * expm1(average);
        fprintf('%s vs %s BD-rate: %+.2f%% over %.2f to %.2f dB\n', ...
            char(names(2)), char(names(1)), bdRate, low, high);
        details = sprintf('%s | BD-rate %+.2f%% over %.2f to %.2f dB', ...
            details, bdRate, low, high);
    else
        fprintf('BD-rate unavailable because the PSNR ranges do not overlap\n');
    end
end

title(ax, [strrep(clipName, '_', ' ') ' rate-distortion curve'], 'Interpreter', 'none');
subtitle(ax, details);
xlabel(ax, 'Bitrate (bits per pixel, log scale)');
ylabel(ax, 'Decoded PSNR (dB)');
legend(ax, 'Location', 'southeast', 'Box', 'off');
exportgraphics(fig, outputFile, 'Resolution', 180);
fprintf('Saved rate-distortion plot to %s\n', outputFile);
if showFigure
    fig.Visible = 'on';
end
end

function coefficients = plotCurve(ax, samples, psnrCenter, label, color, marker, lineStyle)
%Plot measured points even when there are too few for a cubic fit
[psnr, index] = unique(samples.DecodedPSNRdB);
coefficients = [];
if numel(psnr) >= 4
    coefficients = polyfit(psnr - psnrCenter, log(samples.BitsPerPixel(index)), 3);
    fitPsnr = linspace(psnr(1), psnr(end), 150);
    fitRate = exp(polyval(coefficients, fitPsnr - psnrCenter));
    plot(ax, fitRate, fitPsnr, 'Color', color, 'LineStyle', lineStyle, ...
        'LineWidth', 2, 'HandleVisibility', 'off');
end

plot(ax, samples.BitsPerPixel, samples.DecodedPSNRdB, 'LineStyle', 'none', ...
    'Color', color, 'Marker', marker, 'MarkerFaceColor', color, ...
    'MarkerSize', 6, 'DisplayName', label);
end
