% PBL_NO_PLATE  Vehicle number plate recognition.
%   Set imageFile below (or define it in the workspace before running)
%   and run this script. It detects the plate, splits it into characters,
%   reads each character by template matching and prints the plate text.
%
%   Requires: Image Processing Toolbox, and NewTemplates.mat in the
%   current folder (build it with createTemplates if you don't have it).

if ~exist('imageFile', 'var')
    imageFile = 'image1.png';
end
if ~isfile(imageFile)
    error('PBL_No_Plate:noImage', ...
        'Image "%s" not found. Set imageFile to a vehicle photo.', imageFile);
end

img = imread(imageFile);
[plate, bbox, steps] = detectPlate(img);

figure('Name', 'Number plate detection');
subplot(3, 2, 1); imshow(img);              title('Original image');
subplot(3, 2, 2); imshow(steps.edges);      title('Edge detection (Sobel)');
subplot(3, 2, 3); imshow(steps.filled);     title('Dilated and filled');
subplot(3, 2, 4); imshow(img); title('Candidate plate regions');
if isfield(steps, 'boxes')
    for k = 1:size(steps.boxes, 1)
        rectangle('Position', steps.boxes(k,:), 'EdgeColor', 'c', 'LineWidth', 0.5);
    end
end

if isempty(plate)
    error('PBL_No_Plate:noPlate', 'No number plate found in "%s".', imageFile);
end

subplot(3, 2, 5); imshow(img); title('Detected plate');
rectangle('Position', bbox, 'EdgeColor', 'g', 'LineWidth', 2);

[plateText, chars, plateBW, charInfo] = readPlate(plate);
subplot(3, 2, 6); imshow(plateBW); title(sprintf('%d characters found', numel(chars)));
for k = 1:size(charInfo.boxes, 1)
    rectangle('Position', charInfo.boxes(k,:), 'EdgeColor', 'g', 'LineWidth', 1);
end

if isempty(chars)
    error('PBL_No_Plate:noChars', 'No characters found on the detected plate.');
end

fprintf('Number plate: %s\n', plateText);
