function [plate, bbox, steps] = detectPlate(img)
%DETECTPLATE Locate a plate using character rows and edge-based proposals.
%   [PLATE, BBOX, STEPS] returns a grayscale crop, its original-image
%   bounding box, and diagnostic masks. Candidates are scored by the main
%   character row rather than accepting the first wide rectangle.
if size(img, 3) == 3, gray = rgb2gray(img); else, gray = img; end
gray = im2uint8(gray);
plate = []; bbox = [];
if isempty(gray) || min(size(gray)) < 8
    steps = struct('enhanced', gray, 'edges', false(size(gray)), ...
        'filled', false(size(gray)), 'candidates', false(size(gray)));
    return
end
% Bound processing cost and character scales on large images.
scale = min(1, 960 / size(gray, 2));
work = imresize(gray, scale);
[boxes, steps] = legacyCandidates(work);
boxes = boxes(1:min(10, size(boxes, 1)), :);
H = size(work, 1); W = size(work, 2);
enhanced = adapthisteq(work);
threshold = adaptthresh(enhanced, 0.4, 'ForegroundPolarity', 'dark', ...
    'NeighborhoodSize', [41 41]);
dark = ~imbinarize(enhanced, threshold);
masks = {dark, ~dark};
for shape = {[9 19], [21 45]}
    response = imbothat(enhanced, strel('rectangle', shape{1}));
    masks{end+1} = imbinarize(response); %#ok<AGROW>
end
proposals = zeros(0, 4); proposalScores = [];
for m = 1:numel(masks)
    stats = regionprops(masks{m}, 'BoundingBox', 'Area');
    if isempty(stats), continue, end
    b = vertcat(stats.BoundingBox); h = b(:,4); w = b(:,3);
    keep = h >= 7 & h <= min(100, 0.2 * H) & w ./ h >= 0.08 & ...
        w ./ h <= 1.15 & [stats.Area]' >= 0.05 * h.^2;
    b = b(keep, :);
    if size(b,1) > 600
        [~, order] = sort(b(:,4), 'descend'); b = b(order(1:600), :);
    end
    [rows, scores] = findTextRows(b, H);
    for k = 1:numel(rows)
        if numel(rows{k}) < 4, continue, end
        row = b(rows{k}, :); height = median(row(:,4));
        lo = min(row(:,1:2), [], 1); hi = max(row(:,1:2)+row(:,3:4), [], 1);
        lo = max([0.5 0.5], lo - [0.2 0.4] * height);
        hi = min([W+0.5 H+0.5], hi + [0.2 0.4] * height);
        box = [lo hi-lo];
        if box(3)/box(4) < 1.5 || box(3)/box(4) > 9, continue, end
        proposals(end+1,:) = box; %#ok<AGROW>
        proposalScores(end+1) = scores(k); %#ok<AGROW>
    end
end
if ~isempty(proposals)
    [~, uniqueIndices] = unique(round(proposals), 'rows', 'stable');
    proposals = proposals(uniqueIndices, :); proposalScores = proposalScores(uniqueIndices);
    [~, order] = sort(proposalScores, 'descend');
    boxes = [boxes; proposals(order(1:min(30, numel(order))), :)];
end
best = 0;
for k = 1:size(boxes, 1)
    candidate = imcrop(work, boxes(k,:));
    [chars, ~, info] = segmentCharacters(candidate);
    if numel(chars) < 4 || numel(chars) > 12, continue, end
    textWidth = max(info.boxes(:,1)+info.boxes(:,3)) - min(info.boxes(:,1));
    coverage = textWidth / size(candidate,2);
    score = info.score * (0.5 + min(1,coverage));
    if score > best
        best = score; bbox = boxes(k,:) / scale;
    end
end
if ~isempty(bbox), plate = imcrop(gray, bbox); end
steps.boxes = boxes / scale;
steps.score = best;
end

function [boxes, steps] = legacyCandidates(gray)
enhanced = histeq(medfilt2(gray));   % remove noise, then boost contrast

edges = edge(enhanced, 'sobel', 'horizontal') | ...
        edge(enhanced, 'sobel', 'vertical');

% Area thresholds scale with the working image size.
nPixels = numel(gray);
cleaned = bwareaopen(edges, max(20, round(nPixels * 0.0005)));

dilated = imdilate(cleaned, strel('line', 3, 90));   % vertical gaps
dilated = imdilate(dilated, strel('line', 3, 0));    % horizontal gaps
filled  = imfill(dilated, 'holes');

eroded = imerode(bwmorph(filled, 'thin', 1), strel('line', 5, 90));
eroded = imerode(eroded, strel('line', 5, 90));
candidates = bwareaopen(eroded, max(50, round(nPixels * 0.001)));

% Rank regions by shape: plates are wide rectangles that fill most of
% their bounding box. Typical width:height ratios are about 2 to 6.
stats = regionprops(candidates, 'BoundingBox', 'Area', 'Extent');
boxes = zeros(0, 4);
scores = zeros(0, 1);
for k = 1:numel(stats)
    w = stats(k).BoundingBox(3);
    h = stats(k).BoundingBox(4);
    ratio = w / h;
    if ratio < 1.5 || ratio > 8
        continue
    end
    boxes(end + 1, :) = stats(k).BoundingBox; %#ok<AGROW>
    scores(end + 1, 1) = stats(k).Extent * sqrt(stats(k).Area) / ...
        (1 + abs(ratio - 4) / 4); %#ok<AGROW>
end
[~, order] = sort(scores, 'descend');
boxes = boxes(order, :);

steps = struct('enhanced', enhanced, 'edges', edges, ...
    'filled', filled, 'candidates', candidates);
end
