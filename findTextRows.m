function [rows, scores] = findTextRows(boxes, imageHeight)
%FINDTEXTROWS Group character boxes by height, baseline and horizontal gaps.
%   ROWS contains index vectors into BOXES, each ordered left to right.
%   The score favours consistent rows of large characters over captions.
rows = {}; scores = [];
if isempty(boxes), return, end
height = boxes(:, 4);
centre = boxes(:, 2) + height / 2;
for i = 1:size(boxes, 1)
    compatible = height >= 0.75 * height(i) & height <= (4/3) * height(i) & ...
        abs(centre - centre(i)) <= 0.35 * height(i);
    indices = find(compatible);
    [~, order] = sort(boxes(indices, 1)); indices = indices(order);
    gap = boxes(indices(2:end), 1) - ...
        (boxes(indices(1:end-1), 1) + boxes(indices(1:end-1), 3));
    cuts = [0; find(gap > 1.8 * height(i)); numel(indices)];
    for j = 1:numel(cuts)-1
        group = indices(cuts(j)+1:cuts(j+1)); n = numel(group);
        if n > 12, continue, end
        h = median(height(group));
        spread = std(height(group), 1) / h + std(centre(group), 1) / h;
        aspect = median(boxes(group, 3) ./ height(group));
        score = n * (h / imageHeight)^1.2 / (1 + spread) * min(1, aspect / 0.25);
        rows{end+1} = group; %#ok<AGROW>
        scores(end+1) = score; %#ok<AGROW>
    end
end
[scores, order] = sort(scores, 'descend'); rows = rows(order);
end
