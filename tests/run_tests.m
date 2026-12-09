function run_tests(repoDir)
%RUN_TESTS Unit and end-to-end checks for the plate recognition code.
%   RUN_TESTS runs every check against the code in the repository root.
%   It generates its own car images and character templates in a
%   temporary folder, so no data files are needed.
if nargin < 1
    repoDir = fileparts(fileparts(mfilename('fullpath')));
end
addpath(repoDir);
oldDir = pwd;
work = tempname; mkdir(work); cd(work);
cleanup = onCleanup(@() cd(oldDir));
fprintf('Test fixtures: %s\n', work);
fails = 0;

% ---- 1. Build templates from rendered glyphs ----
mkdir('templates');
alphabet = ['A':'Z' '0':'9'];
for c = alphabet
    imwrite(renderText(c, 60), fullfile('templates', [c '.png']));
end
createTemplates('templates');

% ---- 2. readLetter on each glyph, after segmenting it like a plate ----
wrong = '';
for c = alphabet
    g = imread(fullfile('templates', [c '.png']));
    bw = ~imbinarize(g); bw = bwareaopen(bw, 5);
    s = regionprops(bw, 'Image', 'Area'); [~, i] = max([s.Area]);
    got = readLetter(s(i).Image);
    if got ~= c, wrong(end+1) = c; end %#ok<AGROW>
end
fails = fails + check(isempty(wrong), sprintf('readLetter glyphs (wrong: %s)', wrong));

% ---- 3. Blank input returns '?' rather than crashing ----
fails = fails + check(readLetter(false(42, 24)) == '?', 'blank input -> ?');
fails = fails + check(readLetter(true(42, 24)) == '?', 'solid input -> ?');
fails = fails + check(readLetter([]) == '?', 'empty input -> ?');

% Switching a template file must not require "clear readLetter".
t = load('NewTemplates.mat');
prepared = loadCharacterTemplates('NewTemplates.mat');
g = imread(fullfile('templates','A.png'));
fails = fails + check(readLetter(g,prepared)=='A', 'prepared model with grayscale glyph');
fails = fails + check(readLetter(repmat(255-g,1,1,3),prepared)=='A', 'inverted RGB glyph');
NewTemplates = t.NewTemplates(t.TemplateLabels == 'A');
TemplateLabels = 'Z';
save('alternate.mat', 'NewTemplates', 'TemplateLabels');
fails = fails + check(readLetter(NewTemplates{1}, 'alternate.mat') == 'Z', ...
    'explicit template file');
fails = fails + check(readLetter(NewTemplates{1}) == 'A', ...
    'default model after explicit model');

mkdir('otherModel');
save(fullfile('otherModel', 'NewTemplates.mat'), 'NewTemplates', 'TemplateLabels');
cd('otherModel');
got = readLetter(NewTemplates{1});
cd(work);
fails = fails + check(got == 'Z', 'working-folder model switch');

save('NewTemplates.mat', 'NewTemplates', 'TemplateLabels');
fails = fails + check(readLetter(NewTemplates{1}) == 'Z', 'replaced template file');
fails = fails + check(readLetter(NewTemplates{1},prepared)=='A', 'explicit model snapshot');
save('NewTemplates.mat', '-struct', 't');

NewTemplates = zeros(42, 24); %#ok<NASGU>
save('invalid.mat', 'NewTemplates');
try
    readLetter(false(42, 24), 'invalid.mat'); ok = false;
catch e
    ok = strcmp(e.identifier, 'readLetter:badTemplates');
end
fails = fails + check(ok, 'malformed model gives clear error');

% ---- 4. Ties return one answer, not an error ----
t = load('NewTemplates.mat');
NewTemplates = [t.NewTemplates t.NewTemplates(1)];
TemplateLabels = [t.TemplateLabels t.TemplateLabels(1)];
save('NewTemplates.mat', 'NewTemplates', 'TemplateLabels');
fails = fails + check(readLetter(t.NewTemplates{1}) == t.TemplateLabels(1), 'duplicate template tie');

% ---- 5. Old-format file (no labels, 48+ templates) uses legacy order ----
NewTemplates = repmat({false(42, 24)}, 1, 52);
NewTemplates{9} = t.NewTemplates{t.TemplateLabels == 'F'};   % index 9 = 'F'
NewTemplates{50} = t.NewTemplates{t.TemplateLabels == '0'};  % >48 = '0'
save('NewTemplates.mat', 'NewTemplates');
fails = fails + check(readLetter(NewTemplates{9}) == 'F', 'legacy index 9 -> F');
fails = fails + check(readLetter(NewTemplates{50}) == '0', 'legacy index 50 -> 0');

% ---- 6. 1-bit (logical) template images are accepted ----
mkdir('bitTemplates');
for c = alphabet
    imwrite(imbinarize(imread(fullfile('templates', [c '.png']))), ...
        fullfile('bitTemplates', [c '.png']));
end
try
    evalc('createTemplates(''bitTemplates'', ''bit.mat'')'); ok = true;
catch
    ok = false;
end
fails = fails + check(ok, '1-bit template images');

% Logical plate images follow the same segmentation path as grayscale.
plate = renderText('AB12CD3456', 40);
grayChars = segmentCharacters(plate);
logicalChars = segmentCharacters(imbinarize(plate));
fails = fails + check(isequal(grayChars, logicalChars), 'logical plate segmentation');

% Illumination and polarity must not change the main row's character count.
shadow = uint8(double(plate) .* linspace(0.3, 1, size(plate, 2)));
fails = fails + check(numel(segmentCharacters(shadow)) == 10, 'uneven illumination');
fails = fails + check(numel(segmentCharacters(255-plate)) == 10, 'light text on dark plate');

% Captions and a smaller badge must not be read as part of the serial.
caption = renderText('STATE', 14);
decorated = 255 * ones(size(plate,1)+size(caption,1)+8, size(plate,2)+32, 'uint8');
decorated(4:3+size(caption,1), 40:39+size(caption,2)) = caption;
y = size(caption,1)+8;
decorated(y+(1:size(plate,1)), 32+(1:size(plate,2))) = plate;
mid = y + round(size(plate,1)/2);
decorated(mid-9:mid+9, 10:21) = 0;
decorated(mid-6:mid+6, 13:18) = 255;
fails = fails + check(numel(segmentCharacters(decorated)) == 10, 'exclude caption and badge');

% A border-connected glyph is still a glyph; imclearborder would remove it.
bordered = plate;
bordered([1:2 end-1:end], :) = 0;
bordered(:, [1:2 end-1:end]) = 0;
[r, c] = find(plate < 128);
first = min(c); top = min(r(c == first));
bordered(1:top, first) = 0;
fails = fails + check(numel(segmentCharacters(bordered)) == 10, 'border-connected character');

joined = false(36, 70);
joined(8:29, 10:13) = true; joined([8:11 17:20 26:29], 10:21) = true;
joined(8:29, 27:30) = true; joined([8:11 17:20 26:29], 27:38) = true;
joined(19, 22:26) = true;
fails = fails + check(numel(segmentCharacters(joined)) == 2, 'split a thin character bridge');

[emptyPlate, emptyBox] = detectPlate(uint8(255*ones(120,320)));
fails = fails + check(isempty(emptyPlate) && isempty(emptyBox), 'blank scene has no plate');

% Models learned from annotated training crops support whole-plate reading.
createPlateTemplates({plate,255-plate},{'AB12CD3456','AB12CD3456'},'plateModel.mat');
plateModel = loadCharacterTemplates('plateModel.mat');
[text, selected] = readPlate(plate,plateModel);
fails = fails + check(strcmp(text,'AB12CD3456') && numel(selected)==10, ...
    'whole-plate model and segmentation selection');
fails = fails + check(numel(plateModel.Labels)==20 && numel(plateModel.TrainingPlates)==2, ...
    'training glyphs and pattern metadata');
[text, selected] = readPlate(uint8(255*ones(40,200)),plateModel);
fails = fails + check(isempty(text) && isempty(selected), 'blank plate has no recognized text');
try
    createPlateTemplates({plate},{'AB-123'},'invalidPlateModel.mat'); ok=false;
catch e
    ok=strcmp(e.identifier,'createPlateTemplates:labels');
end
fails = fails + check(ok,'invalid plate transcription');

% O and 0 can have identical templates. Position evidence comes from
% training transcriptions, with no expected text supplied at inference.
zero = reshape(prepared.Pixels(:,find(prepared.Labels=='0',1)),prepared.TemplateSize)>0;
NewTemplates = {zero,zero}; TemplateLabels = '0O';
TrainingPlates = {'OO0000','OO0000','OO0000'};
save('patternModel.mat','NewTemplates','TemplateLabels','TrainingPlates');
text = readPlate(renderText('OO0000',40),'patternModel.mat');
fails = fails + check(strcmp(text,'OO0000'),'learned letter/digit pattern');

% ---- 7. Full pipeline on synthetic car images ----
movefile('NewTemplates.mat', 'old.mat'); createTemplates('templates');
plates = {'MH12AB3456', 'KA05MN2024', 'DL8CX9137'};
sizes = [480 640; 768 1024; 300 400];
for k = 1:numel(plates)
    img = makeCar(plates{k}, sizes(k, :));
    imageFile = sprintf('car%d.png', k);
    imwrite(img, imageFile);
    out = evalc('runMain(imageFile)');
    got = strtrim(regexprep(out, '.*Number plate:\s*', ''));
    fails = fails + check(strcmp(got, plates{k}), ...
        sprintf('pipeline %dx%d: expected %s, got %s', sizes(k, 2), sizes(k, 1), plates{k}, got));
end

% ---- 8. Grayscale input no longer crashes ----
imwrite(rgb2gray(makeCar('AB12CD3456', [480 640])), 'gray.png');
out = evalc('runMain(''gray.png'')');
fails = fails + check(contains(out, 'AB12CD3456'), 'grayscale input');

% ---- 9. Missing image gives a clear error ----
try
    runMain('missing.png'); ok = false;
catch e
    ok = strcmp(e.identifier, 'PBL_No_Plate:noImage');
end
fails = fails + check(ok, 'missing image error');

close all force
fprintf('\n%d failure(s)\n', fails);
if fails
    error('run_tests:failed', '%d test(s) failed.', fails);
end
restoreWorkingFolder(oldDir, work);
end

function restoreWorkingFolder(oldDir, work)
cd(oldDir);
if isfolder(work), rmdir(work, 's'); end
end

function runMain(imageFile) %#ok<INUSD>
PBL_No_Plate
end

function f = check(ok, name)
if ok, fprintf('PASS  %s\n', name); else, fprintf('FAIL  %s\n', name); end
f = ~ok;
end

function g = renderText(str, h)
% Render black text on white as a grayscale image, height ~h px.
w = round(h * 0.75 * numel(str)) + h;
fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [0 0 w h * 1.6], 'Color', 'w');
ax = axes(fig, 'Position', [0 0 1 1], 'Visible', 'off', 'XLim', [0 1], 'YLim', [0 1]);
text(ax, 0.5, 0.5, str, 'FontName', 'Arial', 'FontWeight', 'bold', 'FontUnits', 'pixels', ...
    'FontSize', h, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'Color', 'k');
% Render offscreen instead of capturing the display with getframe.
% Display captures can vary with desktop scaling and other MATLAB windows.
pixels = print(fig, '-RGBImage', '-r96');
close(fig);
g = rgb2gray(pixels);
[r, c] = find(g < 128);
pad = round(h * 0.15);
g = g(max(1, min(r) - pad):min(end, max(r) + pad), max(1, min(c) - pad):min(end, max(c) + pad));
end

function img = makeCar(plateText, sz)
H = sz(1); W = sz(2);
rng(1);
img = uint8(150 + 20 * randn(H, W, 3));                       % noisy scene
body = [round(H * 0.3) round(H * 0.9) round(W * 0.15) round(W * 0.85)];
img(body(1):body(2), body(3):body(4), 1) = 140;               % red car body
img(body(1):body(2), body(3):body(4), 2) = 30;
img(body(1):body(2), body(3):body(4), 3) = 30;
txt = renderText(plateText, round(H * 0.06));
pl = 255 * ones(size(txt, 1) + 8, size(txt, 2) + 8, 'uint8');  % white plate
pl(5:end-4, 5:end-4) = txt;
pl([1:2 end-1:end], :) = 0; pl(:, [1:2 end-1:end]) = 0;        % black frame
r0 = round(H * 0.7); c0 = round(W / 2 - size(pl, 2) / 2);
img(r0:r0 + size(pl, 1) - 1, c0:c0 + size(pl, 2) - 1, :) = repmat(pl, 1, 1, 3);
end
