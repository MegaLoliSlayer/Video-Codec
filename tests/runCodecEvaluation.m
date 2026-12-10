function [measurements, comparisons] = runCodecEvaluation(clipFile, width, height, frameCount, showPlayback, options)
%Compare four designs by default, or set Mode="final" to measure HalfPel + RDOQ
arguments
    clipFile (1,1) string = fullfile('data', 'foreman_qcif.y')
    width (1,1) double {mustBeInteger,mustBePositive} = 176
    height (1,1) double {mustBeInteger,mustBePositive} = 144
    frameCount (1,1) double {mustBeInteger,mustBePositive} = 100
    showPlayback (1,1) logical = usejava('desktop')
    options.Mode (1,1) string {mustBeMember(options.Mode, ["comparison", "final"])} = "comparison"
    options.Qualities (1,:) double {mustBeInteger,mustBeInRange(options.Qualities,1,100)} = zeros(1,0)
end

root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'src'));
if isfile(fullfile(root, clipFile))
    clipFile = fullfile(root, clipFile);
end
original = readLuminance(clipFile, width, height, frameCount);
scratch = tempname;
mkdir(scratch);
removeStreams = onCleanup(@() rmdir(scratch, 's'));

finalOnly = options.Mode == "final";
if finalOnly
    labels = "HalfPel + RDOQ";
    estimators = {@codec.motion.estimateHalfPel};
    strength = 0.15;
    defaultQualities = 50;
else
    checkComponents(scratch);
    labels = ["Full Search"; "Full Search + RDOQ"; "HalfPel"; "HalfPel + RDOQ"];
    estimators = {@codec.motion.estimateMotion, @codec.motion.estimateMotion, ...
        @codec.motion.estimateHalfPel, @codec.motion.estimateHalfPel};
    strength = [0 0.15 0 0.15];
    defaultQualities = [10 30 50 70 90];
end
qualities = unique(options.Qualities);
if isempty(qualities)
    qualities = defaultQualities;
end
[~, previewIndex] = min(abs(qualities - 50));
groupSize = 20;
design = repelem(labels, numel(qualities));
quality = repmat(qualities(:), numel(labels), 1);
bits = zeros(size(quality));
psnrDb = zeros(size(quality));
candidates = zeros(size(quality));
matches = false(size(quality));

if showPlayback
    viewer = codecComparisonViewer(original, labels, qualities(previewIndex));
end

try
    %Run the preview quality first so replay can start early
    qualityOrder = [previewIndex, 1:previewIndex-1, previewIndex+1:numel(qualities)];
    for q = qualityOrder
        for d = 1:numel(labels)
            row = (d - 1) * numel(qualities) + q;
            folder = fullfile(scratch, sprintf('stream_%d', row));
            fprintf('Encoding %s at Q%d (%d frames)\n', labels(d), qualities(q), frameCount);
            onEncode = [];
            onDecode = [];
            if showPlayback
                if q == previewIndex
                    onEncode = @(i,frame) viewer.update(d, 'Encoding', i, frame);
                    onDecode = @(i,frame) viewer.update(d, 'Decoding', i, frame);
                else
                    onEncode = @serviceReplay;
                    onDecode = @serviceReplay;
                end
            end
            [stats, encoderFrames] = codec.encodeVideo(clipFile, width, height, ...
                frameCount, folder, qualities(q), estimators{d}, groupSize, strength(d), onEncode);
            fprintf('Decoding %s at Q%d from its saved stream\n', labels(d), qualities(q));
            decoded = codec.decodeVideo(folder, onDecode);

            %Count the actual header, motion and coefficient files together
            files = dir(folder);
            bits(row) = 8 * sum([files(~[files.isdir]).bytes]);
            matches(row) = isequal(encoderFrames, decoded);
            assert(matches(row), 'Reconstruction mismatch for %s at Q%d.', labels(d), qualities(q));
            assert(bits(row) == stats.Bits, 'File-size mismatch for %s at Q%d.', labels(d), qualities(q));
            sumSquaredError = 0;
            for f = 1:frameCount
                err = double(original(:,:,f)) - double(decoded(:,:,f));
                sumSquaredError = sumSquaredError + sum(err.^2, 'all');
            end
            psnrDb(row) = 10 * log10(255^2 * numel(original) / sumSquaredError);
            candidates(row) = stats.Candidates;
        end
        if showPlayback && q == previewIndex
            viewer.startReplay();
        end
    end

    measurements = table(design(:), quality, bits, bits / numel(original), psnrDb, candidates, matches, ...
        'VariableNames', {'Design','Quality','TotalBits','BitsPerPixel','DecodedPSNRdB', ...
        'MotionCandidates','EncoderDecoderMatch'});
    [~, clipName] = fileparts(clipFile);
    folderName = sprintf('%s-%d-frames', clipName, frameCount);
    if finalOnly
        folderName = [folderName '-final'];
    end
    output = fullfile(root, 'results', folderName);
    if ~isfolder(output)
        mkdir(output);
    end
    comparisons = writeCodecEvaluation(measurements, labels, output, showPlayback);
catch problem
    if showPlayback
        viewer.close();
    end
    rethrow(problem)
end
end

function serviceReplay(~, ~)
%Let the desktop process timer and close events while the codec works
drawnow limitrate
end

function original = readLuminance(file, width, height, n)
fid = fopen(file, 'rb');
assert(fid ~= -1, 'Could not open the raw luminance clip: %s', file);
closeFile = onCleanup(@() fclose(fid));
samples = fread(fid, width * height * n, '*uint8');
assert(numel(samples) == width * height * n, ...
    'The clip is too short for %d frames at %d x %d.', n, width, height);
original = permute(reshape(samples, width, height, n), [2 1 3]);
end

function checkComponents(scratch)
%Use known answers before measuring the complete codec
block = reshape(-32:31, 8, 8);
rows = codec.transform.block_dct(block);
restored = codec.transform.block_idct(rows, 8, 8);
assert(max(abs(block - restored), [], 'all') < 1e-10, 'DCT round trip failed.');

[steps, zigzag] = codec.quantization.init_jpegWithBlockSize(8, 50);
coeff = zeros(8);
coeff(1,1) = 35; coeff(1,2) = -17; coeff(2,1) = 14; coeff(8,8) = 140;
levels = codec.quantization.quantizeCoeffBlock(coeff, steps, zigzag, 8);
restored = codec.quantization.dequantizeCoeffVector(levels, steps, zigzag, 8);
assert(isequal(levels([1 2 3 64]), [2 -2 1 1]) && ...
    isequal([restored(1,1),restored(1,2),restored(2,1),restored(8,8)], [32 -22 12 99]), ...
    'Uniform quantizer or zigzag reconstruction failed.');

%A rare DC level costs more bits than zero under the estimated band model
coeffRows = zeros(100,64);
coeffRows(1,1) = 9;
selected = codec.quantization.quantizeRdoq(coeffRows, steps, [1 2 7 22 65], 0.15);
assert(round(coeffRows(1,1) / steps(1)) == 1 && all(selected(:) == 0), ...
    'RDOQ did not select the cheaper zero level.');

entropyFile = fullfile(scratch, 'symbols.bin');
for symbols = {zeros(2,64), [levels; -levels]}
    codec.entropy.entropy_enc(symbols{1}, entropyFile);
    assert(isequal(symbols{1}, codec.entropy.entropy_dec(entropyFile)), ...
        'Arithmetic coding changed the symbols or their shape.');
end

reference = repmat(uint8(1:48), 48, 1);
current = reference;
current(17:32,17:32) = reference(17:32,21:36);
vectors = codec.motion.estimateMotion(current, reference, 16, 8);
assert(isequal(double(reshape(vectors(2,2,:),1,2)), [0 4]) && ...
    isequal(codec.motion.compensateMotion(reference,vectors,16), current), ...
    'Integer motion prediction failed.');

reference = repmat(uint8(16:2:78), 32, 1);
current = reference;
current(1:16,1:16) = current(1:16,1:16) + 1;
vectors = codec.motion.estimateHalfPel(current, reference, 16, 2);
assert(isequal(double(reshape(vectors(1,1,:),1,2)), [0 1]) && ...
    isequal(codec.motion.compensateMotion(reference,vectors,16,2), current), ...
    'Half-pixel motion prediction failed.');
fprintf('Passed transform, quantization, entropy and motion checks.\n');

%Exercise partial image blocks and the last partial coefficient group
probe = reshape(uint8(mod(0:19*17*3-1, 251)), 19, 17, 3);
probePath = fullfile(scratch, 'odd-size.y');
fid = fopen(probePath, 'wb');
fwrite(fid, probe, 'uint8');
fclose(fid);
folder = fullfile(scratch, 'odd-size-stream');
[~, reconstructed] = codec.encodeVideo(probePath, 19, 17, 3, folder, 50, ...
    @codec.motion.estimateHalfPel, 2, 0.15);
decoded = codec.decodeVideo(folder);
assert(isequal(size(decoded), [17 19 3]) && isequal(reconstructed, decoded), ...
    'Odd-size frame or partial coefficient group failed to round-trip.');
fprintf('Passed the 19 x 17 edge-block and partial-group check.\n');
end
