function grid = halfPelReference(reference)
%Build a luma grid with integer and interpolated half-pixel samples

[height, width] = size(reference);
%Whole pixels sit at odd grid indices and half-pixels fill the gaps
grid = zeros(2 * height - 1, 2 * width - 1, 'uint8');
grid(1:2:end, 1:2:end) = reference;
reference = double(reference);

%Replicate edge pixels for the six-tap interpolation filter
taps = [1 -5 20 20 -5 1];
padRows = min(max(-1:(height + 2), 1), height);
padCols = min(max(-1:(width + 2), 1), width);

if width > 1
    horizontal = conv2(reference(:, padCols), taps, 'valid');
    grid(1:2:end, 2:2:end) = uint8(horizontal / 32);
end

if height > 1
    vertical = conv2(reference(padRows, :), taps.', 'valid');
    grid(2:2:end, 1:2:end) = uint8(vertical / 32);
end

if height > 1 && width > 1
    %Keep the first pass unrounded for diagonal interpolation
    diagonal = conv2(horizontal(padRows, :), taps.', 'valid');
    grid(2:2:end, 2:2:end) = uint8(diagonal / 1024);
end
end
