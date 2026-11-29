function [vectors, candidateCounts] = estimateHalfPel(current, reference, blockSize, searchRadius)
%Refine full-search [dy, dx] vectors in half-pixel units

arguments
    current
    reference
    blockSize = 16
    searchRadius = 8
end

[vectors, candidateCounts] = codec.motion.estimateMotion( ...
    current, reference, blockSize, searchRadius);
%Convert the integer match to coordinates on the finer reference grid
vectors = 2 .* vectors;
referenceGrid = double(codec.motion.halfPelReference(reference));
current = double(current);

[height, width] = size(current);
[gridHeight, gridWidth] = size(referenceGrid);
radius = 2 * searchRadius;
neighbors = [-1 0; 0 -1; 0 1; 1 0; -1 -1; -1 1; 1 -1; 1 1];

for blockRow = 1:size(vectors, 1)
    top = (blockRow - 1) * blockSize + 1;
    rows = top:min(top + blockSize - 1, height);
    gridRows = 2 * rows - 1;

    for blockCol = 1:size(vectors, 2)
        left = (blockCol - 1) * blockSize + 1;
        cols = left:min(left + blockSize - 1, width);
        gridCols = 2 * cols - 1;

        target = current(rows, cols);
        centerY = vectors(blockRow, blockCol, 1);
        centerX = vectors(blockRow, blockCol, 2);
        center = referenceGrid(gridRows + centerY, gridCols + centerX);
        bestCost = sum(abs(target - center), 'all');

        %Refine around the integer match and keep it on ties
        for neighbor = 1:size(neighbors, 1)
            dy = centerY + neighbors(neighbor, 1);
            dx = centerX + neighbors(neighbor, 2);
            refRows = gridRows + dy;
            refCols = gridCols + dx;
            if abs(dy) > radius || abs(dx) > radius || ...
                    refRows(1) < 1 || refRows(end) > gridHeight || ...
                    refCols(1) < 1 || refCols(end) > gridWidth
                continue
            end

            candidate = referenceGrid(refRows, refCols);
            cost = sum(abs(target - candidate), 'all');
            candidateCounts(blockRow, blockCol) = candidateCounts(blockRow, blockCol) + 1;
            if cost < bestCost
                bestCost = cost;
                vectors(blockRow, blockCol, 1) = dy;
                vectors(blockRow, blockCol, 2) = dx;
            end
        end
    end
end
end
