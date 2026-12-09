function result = demo_plate(outputDir)
%DEMO_PLATE Generate a self-contained synthetic recognition walkthrough.
%   RESULT = DEMO_PLATE() writes a car image, synthetic glyph templates,
%   a six-stage PNG and an animated GIF to demo-output/ beside this file.
%   DEMO_PLATE(OUTPUTDIR) selects another destination. No downloads or
%   existing NewTemplates.mat are needed. Requires Image Processing Toolbox.
%   The same font supplies templates and scene text: this demonstrates
%   functionality, not accuracy on independent photos.
if nargin < 1
    outputDir = fullfile(fileparts(mfilename('fullpath')), 'demo-output');
end
if ~isfolder(outputDir), mkdir(outputDir); end
templateDir = fullfile(outputDir, 'templates');
if ~isfolder(templateDir), mkdir(templateDir); end
savedRng = rng;
restoreRng = onCleanup(@() rng(savedRng)); %#ok<NASGU>

alphabet = ['A':'Z' '0':'9'];
for c = alphabet
    imwrite(renderText(c, 60), fullfile(templateDir, [c '.png']));
end
modelFile = fullfile(outputDir, 'NewTemplates.mat');
createTemplates(templateDir, modelFile);
expected = 'MH12AB3456';
img = makeCar(expected);
imwrite(img, fullfile(outputDir, 'synthetic_car.png'));
[plate, bbox, steps] = detectPlate(img);
if isempty(plate)
    error('demo_plate:noPlate', 'The synthetic demonstration plate was not detected.');
end
[plateText, chars, bw, info] = readPlate(plate, modelFile);
if ~strcmp(plateText, expected)
    error('demo_plate:unexpectedText', 'Expected %s; read %s.', expected, plateText);
end

fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'pixels', ...
    'Position', [0 0 1100 760]);
closeFigure = onCleanup(@() close(fig)); %#ok<NASGU>
annotation(fig, 'textbox', [0 0.94 1 0.05], 'String', ...
    'Synthetic plate recognition | MATLAB', 'EdgeColor', 'none', ...
    'HorizontalAlignment', 'center', 'FontWeight', 'bold', ...
    'FontSize', 18, 'Color', [0.12 0.12 0.12]);
annotation(fig, 'textbox', [0 0.90 1 0.04], 'String', ...
    'Generated scene and matching font templates | functionality demo', ...
    'EdgeColor', 'none', 'HorizontalAlignment', 'center', ...
    'FontSize', 11, 'Color', [0.3 0.3 0.3]);
layout = tiledlayout(fig, 2, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
layout.Units = 'normalized';
layout.OuterPosition = [0 0 1 0.88];
labels = {'1. Input scene', '2. Contrast enhancement', '3. Candidate regions', ...
    '4. Selected plate crop', '5. Selected character row', ['6. Read: ' plateText]};
axesList = gobjects(1, 6);
for k = 1:6
    ax = nexttile(layout); axesList(k) = ax;
    switch k
        case 1
            imshow(img, 'Parent', ax);
        case 2
            imshow(steps.enhanced, 'Parent', ax);
        case 3
            imshow(img, 'Parent', ax);
            for j = 1:size(steps.boxes, 1)
                rectangle(ax, 'Position', steps.boxes(j,:), ...
                    'EdgeColor', [0 0.7 0.8], 'LineWidth', 1);
            end
            rectangle(ax, 'Position', bbox, 'EdgeColor', [0 0.8 0], 'LineWidth', 2);
        case 4
            imshow(plate, 'Parent', ax);
        case 5
            imshow(bw, 'Parent', ax);
            for j = 1:size(info.boxes, 1)
                rectangle(ax, 'Position', info.boxes(j,:), ...
                    'EdgeColor', [0 0.8 0], 'LineWidth', 1);
            end
        case 6
            montage(chars, 'Parent', ax, 'Size', [1 NaN], 'BorderSize', 3);
    end
    title(ax, labels{k}, 'FontSize', 12, 'Interpreter', 'none');
end

% Record actual pipeline outputs, revealing one stage at a time.
% Rendering offscreen avoids dependencies on screen size or open windows.
gifFile = fullfile(outputDir, 'synthetic_demo.gif');
for stage = 1:6
    for k = 1:6
        if k <= stage, visibility = 'on'; else, visibility = 'off'; end
        set(axesList(k).Children, 'Visible', visibility);
        if k == stage, color = [0 0.4 0.55]; else, color = [0.2 0.2 0.2]; end
        axesList(k).Title.Color = color;
    end
    drawnow;
    pixels = print(fig, '-RGBImage', '-r96');
    [indexed, palette] = rgb2ind(pixels, 256);
    if stage == 6, delay = 3; else, delay = 1; end
    if stage == 1
        imwrite(indexed, palette, gifFile, 'gif', 'LoopCount', Inf, 'DelayTime', delay);
    else
        imwrite(indexed, palette, gifFile, 'gif', 'WriteMode', 'append', 'DelayTime', delay);
    end
end
pngFile = fullfile(outputDir, 'synthetic_demo.png');
imwrite(pixels, pngFile);
result = struct('text', plateText, 'bbox', bbox, 'characterCount', numel(chars), ...
    'imageFile', fullfile(outputDir, 'synthetic_car.png'), ...
    'modelFile', modelFile, 'pngFile', pngFile, 'gifFile', gifFile);
fprintf('Number plate: %s (%d characters)\n', plateText, numel(chars));
fprintf('Walkthrough: %s\n', gifFile);
end

function g = renderText(str, h)
w = round(h * 0.75 * numel(str)) + h;
fig = figure('Visible', 'off', 'Units', 'pixels', ...
    'Position', [0 0 w h * 1.6], 'Color', 'w');
closeFigure = onCleanup(@() close(fig)); %#ok<NASGU>
ax = axes(fig, 'Position', [0 0 1 1], 'Visible', 'off', 'XLim', [0 1], 'YLim', [0 1]);
text(ax, 0.5, 0.5, str, 'FontName', 'Arial', 'FontWeight', 'bold', ...
    'FontUnits', 'pixels', 'FontSize', h, 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'Color', 'k');
g = rgb2gray(print(fig, '-RGBImage', '-r96'));
[r, c] = find(g < 128);
pad = round(h * 0.15);
g = g(max(1, min(r)-pad):min(end, max(r)+pad), ...
    max(1, min(c)-pad):min(end, max(c)+pad));
end

function img = makeCar(plateText)
H = 480; W = 640;
rng(1);
img = uint8(150 + 20 * randn(H, W, 3));
img(144:432, 96:544, 1) = 140;
img(144:432, 96:544, 2:3) = 30;
txt = renderText(plateText, round(H * 0.06));
pl = 255 * ones(size(txt, 1)+8, size(txt, 2)+8, 'uint8');
pl(5:end-4, 5:end-4) = txt;
pl([1:2 end-1:end], :) = 0; pl(:, [1:2 end-1:end]) = 0;
r0 = round(H * 0.7); c0 = round(W/2-size(pl, 2)/2);
img(r0:r0+size(pl, 1)-1, c0:c0+size(pl, 2)-1, :) = repmat(pl, 1, 1, 3);
end
