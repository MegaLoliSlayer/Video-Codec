function levels = quantizeRdoq(coefficients, quantSteps, bandEdges, strength)
%Choose P-frame coefficient levels using distortion and estimated bits

levels = round(coefficients ./ quantSteps);
%Scale the bit penalty with the square of the DC quantization step
lambda = strength * quantSteps(1)^2;

for band = 1:(numel(bandEdges) - 1)
    columns = bandEdges(band):(bandEdges(band + 1) - 1);
    values = coefficients(:, columns);
    steps = quantSteps(columns);
    rounded = levels(:, columns);

    %Estimate symbol costs from the rounded coefficients in this band
    minLevel = min(0, min(rounded(:)));
    maxLevel = max(0, max(rounded(:)));
    counts = accumarray(rounded(:) - minLevel + 1, 1, ...
        [maxLevel - minLevel + 1, 1]);
    %Give unobserved levels a finite cost because they are still candidates
    counts(counts == 0) = 1;
    rateCost = log2(sum(counts) ./ counts);

    bestLevel = rounded;
    bestCost = levelCost(values, rounded, steps, rateCost, minLevel, lambda);

    %Try moving each rounded level one step toward zero
    closer = rounded - sign(rounded);
    closerCost = levelCost(values, closer, steps, rateCost, minLevel, lambda);
    useCloser = closerCost < bestCost;
    bestLevel(useCloser) = closer(useCloser);
    bestCost(useCloser) = closerCost(useCloser);

    %Use zero where it gives the lowest rate-distortion cost
    zeroCost = values.^2 + lambda * rateCost(1 - minLevel);
    bestLevel(zeroCost < bestCost) = 0;
    levels(:, columns) = bestLevel;
end
end

function cost = levelCost(values, levels, steps, rateCost, minLevel, lambda)
estimatedBits = reshape(rateCost(levels - minLevel + 1), size(levels));
cost = (values - levels .* steps).^2 + lambda * estimatedBits;
end
