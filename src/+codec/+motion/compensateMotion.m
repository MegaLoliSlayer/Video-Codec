function prediction = compensateMotion(reference, vectors, blockSize, motionScale)
%COMPENSATEMOTION Build a prediction from the reference frame and [dy, dx] vectors

arguments
    reference
    vectors
    blockSize = 16
    motionScale = 1
end

[height, width] = size(reference);
%Keep the reference frame's size and pixel type
prediction = zeros(size(reference), 'like', reference);

%Use a denser reference grid when offsets are in half-pixel units
referenceGrid = reference;
if motionScale == 2
    referenceGrid = codec.motion.halfPelReference(reference);
end

%Clip the block rows and columns at the frame edges
for blockRow = 1:size(vectors, 1)
    top = (blockRow - 1) * blockSize + 1;
    rows = top:min(top + blockSize - 1, height);

    for blockCol = 1:size(vectors, 2)
        left = (blockCol - 1) * blockSize + 1;
        cols = left:min(left + blockSize - 1, width);

        %Map each block pixel to the reference grid before applying the vector
        dy = double(vectors(blockRow, blockCol, 1));
        dx = double(vectors(blockRow, blockCol, 2));
        refRows = motionScale * (rows - 1) + 1 + dy;
        refCols = motionScale * (cols - 1) + 1 + dx;
        prediction(rows, cols) = referenceGrid(refRows, refCols);
    end
end
end
