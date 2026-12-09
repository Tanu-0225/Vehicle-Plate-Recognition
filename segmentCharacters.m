function [chars, bw, info, alternatives] = segmentCharacters(plate)
%SEGMENTCHARACTERS Extract the main text row from a cropped number plate.
%   Returns white-on-black character images in left-to-right order.
%   Global and local thresholds, in both polarities, are compared by row
%   geometry. INFO contains the selected boxes and their geometry score.
%   ALTERNATIVES returns each threshold's candidate row for readPlate.
chars = {};
bw = false(size(plate, 1), size(plate, 2));
info = struct('boxes', zeros(0, 4), 'score', 0);
alternatives = struct('chars', {}, 'bw', {}, 'boxes', {}, 'score', {});
if isempty(plate), return, end
if size(plate, 3) == 3, plate = rgb2gray(plate); end
H = size(plate, 1); W = size(plate, 2);
if H < 3 || W < 3, return, end
if islogical(plate)
    masks = {plate, ~plate};
else
    plate = im2uint8(plate);
    globalMask = imbinarize(plate);
    neighbourhood = min(2 * floor(([H W] - 1) / 2) + 1, [31 61]);
    dark = adaptthresh(plate, 0.45, 'ForegroundPolarity', 'dark', ...
        'NeighborhoodSize', neighbourhood);
    light = adaptthresh(plate, 0.45, 'ForegroundPolarity', 'bright', ...
        'NeighborhoodSize', neighbourhood);
    masks = {~globalMask, globalMask, ~imbinarize(plate, dark), imbinarize(plate, light)};
end
for m = 1:numel(masks)
    mask = cleanMask(masks{m});
    stats = regionprops(mask, 'BoundingBox', 'Image', 'Area');
    if isempty(stats), continue, end
    boxes = vertcat(stats.BoundingBox); h = boxes(:, 4); w = boxes(:, 3);
    keep = h >= max(3, 0.22 * H) & h <= 0.98 * H & ...
        w ./ h >= 0.1 & w ./ h <= 1.15 & ...
        [stats.Area]' >= max(2, 0.04 * h.^2);
    stats = stats(keep); boxes = boxes(keep, :);
    [rows, scores] = findTextRows(boxes, H);
    if isempty(scores), continue, end
    selected = rows{1};
    if nargout >= 4
        alternatives(end+1) = struct('chars', {{stats(selected).Image}}, ...
            'bw', mask, 'boxes', boxes(selected,:), 'score', scores(1)); %#ok<AGROW>
    end
    if scores(1) <= info.score, continue, end
    chars = {stats(selected).Image}; bw = mask;
    info = struct('boxes', boxes(selected, :), 'score', scores(1));
end
end

function mask = cleanMask(mask)
[H, W] = size(mask);
% Remove frame strokes near the boundary without dropping whole glyphs.
horizontal = imopen(mask, strel('rectangle', [1 max(3, round(0.6 * W))]));
vertical = imopen(mask, strel('rectangle', [max(3, round(0.9 * H)) 1]));
borderRows = false(H, W);
b = max(1, round(0.12 * H)); borderRows([1:b end-b+1:end], :) = true;
borderCols = false(H, W);
b = max(1, round(0.08 * W)); borderCols(:, [1:b end-b+1:end]) = true;
mask = mask & ~(horizontal & borderRows) & ~(vertical & borderCols);
mask([1 end], :) = false; mask(:, [1 end]) = false;
mask = bwareaopen(mask, 2);
% Split thin bridges between adjacent glyphs at a projection valley.
for pass = 1:2
    stats = regionprops(mask, 'BoundingBox', 'Image');
    for k = 1:numel(stats)
        box = stats(k).BoundingBox; glyph = stats(k).Image;
        [h, w] = size(glyph);
        if w / h <= 0.95 || w / h > 3, continue, end
        margin = max(2, ceil(0.25 * h)); columns = margin:w-margin;
        if isempty(columns), continue, end
        projection = sum(glyph, 1); [v, j] = min(projection(columns));
        if v <= max(1, floor(0.12 * h))
            x = floor(box(1)) + columns(j); y = floor(box(2)) + (1:h);
            mask(y, x) = false;
        end
    end
end
end
