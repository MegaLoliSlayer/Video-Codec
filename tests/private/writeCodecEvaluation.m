function comparisons = writeCodecEvaluation(measurements, labels, outputDir, showFigures)
%Save the measured points and plots, plus BD-rates when comparing designs

labels = labels(:);
if ~isfolder(outputDir)
    mkdir(outputDir);
end
writetable(measurements, fullfile(outputDir, 'measurements.csv'));

rateFigure = figure('Visible', 'off', 'Name', 'Rate-distortion comparison', ...
    'NumberTitle', 'off', 'Color', 'white', 'Position', [100 100 880 570]);
sweepFigure = figure('Visible', 'off', 'Name', 'Quality-factor sweep', ...
    'NumberTitle', 'off', 'Color', 'white', 'Position', [130 130 1050 495]);
if ~showFigures
    closeRate = onCleanup(@() delete(rateFigure));
    closeSweep = onCleanup(@() delete(sweepFigure));
end

rd = axes(rateFigure);
layout = tiledlayout(sweepFigure, 1, 2, 'TileSpacing', 'compact');
psnr = nexttile(layout);
rate = nexttile(layout);
for ax = [rd psnr rate]
    hold(ax, 'on');
    grid(ax, 'on');
end
rd.XScale = 'log';
title(rd, 'Rate–distortion comparison');
xlabel(rd, 'Bits per luminance pixel (log scale)');
ylabel(rd, 'Decoded luminance PSNR (dB)');
title(psnr, 'Reconstruction quality');
xlabel(psnr, 'Quality factor');
ylabel(psnr, 'Decoded luminance PSNR (dB)');
title(rate, 'Compressed size');
xlabel(rate, 'Quality factor');
ylabel(rate, 'Bits per luminance pixel');
qualityTicks = unique(measurements.Quality);
xticks(psnr, qualityTicks);
xticks(rate, qualityTicks);
if numel(qualityTicks) > 1
    qualityLimits = [qualityTicks(1) qualityTicks(end)];
    padding = 0.03 * diff(qualityLimits);
    xlim(psnr, qualityLimits + [-padding padding]);
    xlim(rate, qualityLimits + [-padding padding]);
end

colors = [0.12 0.32 0.52; 0.76 0.30 0.10; 0.48 0.33 0.62; 0.00 0.43 0.40];
markers = {'o', 'd', '^', 's'};
styles = {'--', '-.', ':', '-'};
valid = isfinite(measurements.DecodedPSNRdB) & isfinite(measurements.BitsPerPixel) ...
    & measurements.BitsPerPixel > 0;
center = mean(measurements.DecodedPSNRdB(valid));
fits = nan(numel(labels), 4);
ranges = nan(numel(labels), 2);
for design = 1:numel(labels)
    selected = measurements.Design == labels(design);
    samples = sortrows(measurements(selected, :), 'Quality');
    appearance = {'Color', colors(design, :), 'Marker', markers{design}, ...
        'LineStyle', styles{design}, 'LineWidth', 1.6, 'DisplayName', char(labels(design))};
    plot(psnr, samples.Quality, samples.DecodedPSNRdB, appearance{:});
    plot(rate, samples.Quality, samples.BitsPerPixel, appearance{:});

    samples = measurements(selected & valid, :);
    [quality, indices] = unique(samples.DecodedPSNRdB);
    if numel(quality) >= 4
        %Fit log rate on the measured PSNR interval, as in runVideoBenchmark
        fits(design, :) = polyfit(quality - center, log(samples.BitsPerPixel(indices)), 3);
        ranges(design, :) = [quality(1) quality(end)];
        curveQuality = linspace(quality(1), quality(end), 200);
        curveRate = exp(polyval(fits(design, :), curveQuality - center));
        plot(rd, curveRate, curveQuality, 'LineStyle', styles{design}, ...
            'Color', colors(design, :), 'LineWidth', 1.8, 'HandleVisibility', 'off');
    end
    plot(rd, samples.BitsPerPixel, samples.DecodedPSNRdB, 'LineStyle', 'none', ...
        'Color', colors(design, :), 'Marker', markers{design}, 'MarkerSize', 7, ...
        'LineWidth', 1.6, 'DisplayName', char(labels(design)));
end
if any(valid)
    measuredRates = measurements.BitsPerPixel(valid);
    limits = [min(measuredRates) / 1.12, max(measuredRates) * 1.12];
    xlim(rd, limits);
    decades = 10 .^ (floor(log10(limits(1))):ceil(log10(limits(2))));
    ticks = sort(reshape([1; 2; 5] * decades, 1, []));
    ticks = ticks(ticks >= limits(1) & ticks <= limits(2));
    if numel(ticks) >= 2
        xticks(rd, ticks);
        xtickformat(rd, '%.3g');
    end
end
legend(rd, 'Location', 'best', 'Interpreter', 'none');
sweepLegend = legend(psnr, 'Location', 'southoutside', 'Interpreter', 'none');
sweepLegend.Layout.Tile = 'south';
sweepLegend.NumColumns = 2;

%Integrate the difference of the same fits used for the plotted curves
count = numel(labels) - 1;
low = nan(count, 1);
high = nan(count, 1);
bdRate = nan(count, 1);
for index = 1:count
    design = index + 1;
    if all(isfinite(fits([1 design], :)), 'all')
        overlap = [max(ranges([1 design], 1)), min(ranges([1 design], 2))];
        if overlap(2) > overlap(1)
            low(index) = overlap(1);
            high(index) = overlap(2);
            integral = polyint(fits(design, :) - fits(1, :));
            meanLogRatio = diff(polyval(integral, overlap - center)) / diff(overlap);
            bdRate(index) = 100 * expm1(meanLogRatio);
        end
    end
end
comparisons = table(labels(2:end, :), repmat(labels(1), count, 1), low, high, bdRate, ...
    'VariableNames', {'Design', 'Reference', 'MinPSNRdB', 'MaxPSNRdB', 'BDRatePct'});
if count > 0
    writetable(comparisons, fullfile(outputDir, 'bd-rate.csv'));
end
exportgraphics(rd, fullfile(outputDir, 'rate-distortion.png'), 'Resolution', 180);
exportgraphics(layout, fullfile(outputDir, 'quality-sweep.png'), 'Resolution', 180);
if showFigures
    rateFigure.Visible = 'on';
    sweepFigure.Visible = 'on';
end
disp(measurements);
if count > 0
    disp(comparisons);
end
fprintf('Saved evaluation results to %s\n', outputDir);
end
