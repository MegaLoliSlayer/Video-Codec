function viewer = codecComparisonViewer(original, labels, previewQ)
%Show live reconstructions, then loop the separately decoded clips in sync

tag = 'CodecSubmissionComparison';
delete(findall(groot, 'Type', 'figure', 'Tag', tag));
fig = figure('Name', 'Codec reconstruction comparison', 'NumberTitle', 'off', ...
    'Tag', tag, 'Color', 'white', 'Units', 'normalized', ...
    'Position', [0.04 0.17 0.92 0.64], 'MenuBar', 'none', 'ToolBar', 'none');
colormap(fig, gray(256));

designCount = numel(labels);
frameCount = size(original, 3);
columnCount = designCount + 1;
%Fit the initial window to two rows of frames on the current display
fig.Units = 'pixels';
window = fig.Position;
frameAspect = size(original, 2) / size(original, 1);
contentHeight = ceil(2 * window(3) / (columnCount * frameAspect)) + 120;
openingHeight = min(window(4), contentHeight);
fig.Position = [window(1) window(2)+(window(4)-openingHeight)/2 window(3) openingHeight];
captions = ["Original"; labels(:)];
textStyle = {'Style', 'text', 'Units', 'pixels', 'BackgroundColor', 'white', ...
    'ForegroundColor', [0.1 0.1 0.1], 'FontUnits', 'pixels'};
status = uicontrol(fig, textStyle{:}, 'Tag', 'CodecPlaybackStatus', ...
    'String', sprintf('Q%d  |  Waiting for the first frame', previewQ), ...
    'HorizontalAlignment', 'left', 'FontWeight', 'bold');
columnLabels = gobjects(columnCount, 1);
for labelIndex = 1:columnCount
    columnLabels(labelIndex) = uicontrol(fig, textStyle{:}, ...
        'Tag', 'CodecPlaybackColumnLabel', 'HorizontalAlignment', 'center', ...
        'FontWeight', 'bold');
end
ruleStyle = {'Style', 'text', 'Units', 'pixels', 'String', '', ...
    'BackgroundColor', [0.80 0.82 0.84]};
headerRule = uicontrol(fig, ruleStyle{:});
rowRule = uicontrol(fig, ruleStyle{:});
sourceImage = makePanel([0 255]);
sourceImage.CData = original(:, :, 1);
sourceImage.Visible = 'on';

reconImages = gobjects(designCount, 1);
errorImages = gobjects(designCount, 1);
for panel = 1:designCount
    reconImages(panel) = makePanel([0 255]);
    errorImages(panel) = makePanel([0 32]);
end
errorKey = uicontrol(fig, textStyle{:}, 'HorizontalAlignment', 'center', ...
    'String', {'Absolute luminance error', 'Black = 0', 'White = 32 or higher'});

decoded = cell(designCount, 1);
decodedThrough = zeros(designCount, 1);
replayTimer = [];
replayIndex = 0;
lastPaint = tic;
fig.DeleteFcn = @releaseTimer;
fig.SizeChangedFcn = @arrange;
viewer = struct('update', @update, 'startReplay', @startReplay, 'close', @closeViewer);
arrange();
drawnow;

    function im = makePanel(limits)
        ax = axes(fig, 'Units', 'pixels');
        im = imagesc(ax, original(:, :, 1), limits);
        im.Visible = 'off';
        axis(ax, 'image');
        axis(ax, 'off');
    end

    function arrange(varargin)
        %Reserve independent rows for the status, design names and image pairs
        bounds = getpixelposition(fig);
        width = bounds(3);
        height = bounds(4);
        margin = max(8, min(24, round(width * 0.018)));
        gutter = max(4, min(16, round(width * 0.012)));
        colWidth = max(1, floor((width - 2*margin - (columnCount-1)*gutter) / columnCount));
        left = margin + (0:columnCount-1) * (colWidth + gutter);
        compact = colWidth < 165;
        status.FontSize = 18 - 3*compact;
        statusHeight = ceil(status.Extent(4)) + 5;
        statusBottom = height - 12 - statusHeight;
        status.Position = [margin statusBottom width-2*margin statusHeight];
        headerY = statusBottom - 6;
        headerRule.Position = [margin headerY width-2*margin 1];

        for column = 1:columnCount
            caption = char(captions(column));
            if compact
                caption = strsplit(caption, ' + ', 'CollapseDelimiters', false);
                if numel(caption) > 1
                    caption{2} = ['+ ' caption{2}];
                end
            end
            set(columnLabels(column), 'FontSize', 15-2*compact, 'String', caption);
        end
        extents = vertcat(columnLabels.Extent);
        textHeights = ceil(extents(:,4)) + 3;
        labelTop = headerY - 10;
        labelHeight = max(textHeights);
        for column = 1:columnCount
            bottom = labelTop - floor((labelHeight + textHeights(column))/2);
            columnLabels(column).Position = [left(column) bottom colWidth textHeights(column)];
        end

        imageTop = labelTop - labelHeight - 8;
        rowGap = 22;
        imageHeight = max(1, floor(min(colWidth / frameAspect, (imageTop - 10 - rowGap)/2)));
        imageWidth = max(1, round(imageHeight * frameAspect));
        imageLeft = left + floor((colWidth - imageWidth) / 2);
        reconBottom = imageTop - imageHeight;
        errorBottom = reconBottom - rowGap - imageHeight;
        rowRule.Position = [margin reconBottom-rowGap/2 width-2*margin 1];
        topImages = [sourceImage; reconImages];
        for column = 1:columnCount
            topImages(column).Parent.Position = [imageLeft(column) reconBottom imageWidth imageHeight];
            if column > 1
                errorImages(column-1).Parent.Position = [imageLeft(column) errorBottom imageWidth imageHeight];
            end
        end
        if compact
            keyText = {'Absolute luminance', 'error', 'Black = 0', 'White = 32+'};
        else
            keyText = {'Absolute luminance error', 'Black = 0', 'White = 32 or higher'};
        end
        set(errorKey, 'String', keyText, 'FontSize', 14-2*compact);
        keyHeight = ceil(errorKey.Extent(4)) + 3;
        errorKey.Position = [left(1) errorBottom+(imageHeight-keyHeight)/2 colWidth keyHeight];
    end

    function update(design, stage, frameIndex, frame)
        if ~isgraphics(fig)
            return
        end
        if strcmpi(stage, 'Decoding')
            if isempty(decoded{design})
                decoded{design} = zeros(size(original), 'like', original);
            end
            decoded{design}(:, :, frameIndex) = frame;
            decodedThrough(design) = frameIndex;
        end
        %Cache every decoded frame, even when live painting skips a refresh
        if frameIndex ~= 1 && frameIndex ~= frameCount && toc(lastPaint) < 1/12
            return
        end
        phase = sprintf('%s %s', char(stage), char(labels(design)));
        paint(frameIndex, design, frame, phase);
        drawnow;
        lastPaint = tic;
    end

    function paint(frameIndex, liveDesign, liveFrame, phase)
        reference = original(:, :, frameIndex);
        sourceImage.CData = reference;
        status.String = sprintf('Q%d  |  %s  |  Frame %d of %d', ...
            previewQ, phase, frameIndex, frameCount);
        for designIndex = 1:designCount
            if designIndex == liveDesign
                reconstruction = liveFrame;
            elseif frameIndex <= decodedThrough(designIndex)
                reconstruction = decoded{designIndex}(:, :, frameIndex);
            else
                reconImages(designIndex).Visible = 'off';
                errorImages(designIndex).Visible = 'off';
                continue
            end
            %Subtract signed values so errors in both directions remain visible
            difference = uint8(abs(int16(reference) - int16(reconstruction)));
            set(reconImages(designIndex), 'CData', reconstruction, 'Visible', 'on');
            set(errorImages(designIndex), 'CData', difference, 'Visible', 'on');
        end
    end

    function startReplay()
        if ~isgraphics(fig) || ~isempty(replayTimer)
            return
        end
        replayTimer = timer('ExecutionMode', 'fixedRate', 'BusyMode', 'drop', ...
            'Period', 0.1, 'TimerFcn', @nextFrame);
        start(replayTimer);
    end

    function nextFrame(~, ~)
        if isgraphics(fig)
            replayIndex = mod(replayIndex, frameCount) + 1;
            paint(replayIndex, 0, [], 'Decoded playback');
            drawnow limitrate nocallbacks;
        end
    end

    function closeViewer()
        if isgraphics(fig)
            delete(fig);
        end
    end

    function releaseTimer(~, ~)
        if ~isempty(replayTimer) && isvalid(replayTimer)
            stop(replayTimer);
            delete(replayTimer);
        end
    end
end
