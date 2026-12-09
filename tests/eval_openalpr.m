function results = eval_openalpr(dataDir, outDir)
%EVAL_OPENALPR Measure accuracy on real photos from the OpenALPR benchmark.
%   EVAL_OPENALPR(DATADIR) evaluates on the dataset cloned into DATADIR:
%       git clone https://github.com/openalpr/benchmarks.git
%   EVAL_OPENALPR(DATADIR, OUTDIR) writes working files to OUTDIR
%   (default: a temporary folder).
%
%   For each region (eu, us, br), ~30% of the photos supply character
%   templates and the other ~70% are the test set. Each stage is scored
%   separately: plate found, characters split, characters read, and the
%   whole plate read end to end.
%   RESULTS is a table of rates in [0, 1], also saved as
%   benchmark_results.csv in OUTDIR. split_manifest.csv records which
%   images supplied templates and which were held out for testing.
if nargin < 2
    outDir = tempname;
end
if ~isfolder(dataDir)
    error('eval_openalpr:noDataset', 'Dataset folder not found: %s.', dataDir);
end
% Resolve both paths before cd, so relative arguments work as documented.
[~, dataInfo] = fileattrib(dataDir);
dataDir = dataInfo.Name;
repoDir = fileparts(fileparts(mfilename('fullpath')));
addpath(repoDir);
if ~isfolder(outDir), mkdir(outDir); end
[~, outInfo] = fileattrib(outDir);
outDir = outInfo.Name;
oldDir = cd(outDir);
restore = onCleanup(@() cd(oldDir));
regions = {'eu', 'us', 'br'};
rows = {};
manifest = cell(0, 4);
predictions = cell(0, 9);
for ri = 1:numel(regions)
    reg = regions{ri};
    ann = readAnnotations(fullfile(dataDir, 'endtoend', reg));
    if numel(ann) < 2
        error('eval_openalpr:noAnnotations', ...
            'Need at least two annotated images in %s.', ...
            fullfile(dataDir, 'endtoend', reg));
    end
    rng(42);
    order = randperm(numel(ann));
    nTpl = round(0.3 * numel(ann));
    tplSet = ann(order(1:nTpl));
    testSet = ann(order(nTpl + 1:end));
    for k = 1:numel(tplSet)
        manifest(end + 1, :) = {reg, 'template', ...
            erase(tplSet(k).file, [dataDir filesep]), tplSet(k).text}; %#ok<AGROW>
    end
    for k = 1:numel(testSet)
        manifest(end + 1, :) = {reg, 'test', ...
            erase(testSet(k).file, [dataDir filesep]), testSet(k).text}; %#ok<AGROW>
    end

    % ---- Build templates from the template split (ground-truth crops) ----
    trainingCrops = cell(1,numel(tplSet));
    for k = 1:numel(tplSet)
        trainingCrops{k} = cropGray(tplSet(k));
    end
    modelFile = fullfile(outDir,'NewTemplates.mat');
    evalc('createPlateTemplates(trainingCrops, {tplSet.text}, modelFile)');
    model = loadCharacterTemplates(modelFile);
    tplChars = unique(model.Labels);

    % ---- Score the test split ----
    n = numel(testSet);
    fprintf('Evaluating %s: %d held-out images\n', reg, n);
    detOK = false(n, 1); segOK = false(n, 1); ocrOK = false(n, 1); e2eOK = false(n, 1);
    charTotal = 0; charRight = 0;
    for k = 1:n
        a = testSet(k);
        img = imread(a.file);
        % Stage 1: plate detection (IoU >= 0.5 with ground truth)
        [plate, bbox] = detectPlate(img);
        overlap = 0;
        if ~isempty(bbox), overlap = iou(bbox, a.box); end
        detOK(k) = overlap >= 0.5;
        % Stages 2-3: segmentation and OCR on the ground-truth crop
        [txt, chars] = readPlate(cropGray(a),model);
        segOK(k) = numel(chars) == numel(a.text);
        if segOK(k)
            ocrOK(k) = strcmp(txt, a.text);
            charTotal = charTotal + numel(txt);
            charRight = charRight + sum(txt == a.text);
        end
        % End to end: detected plate -> text
        predictedText = '';
        if ~isempty(plate)
            predictedText = readPlate(plate,model);
            e2eOK(k) = strcmp(predictedText, a.text);
        end
        predictions(end+1, :) = {reg, erase(a.file, [dataDir filesep]), ...
            a.text, predictedText, overlap, numel(chars), detOK(k), segOK(k), e2eOK(k)}; %#ok<AGROW>
        if mod(k,25) == 0, fprintf('  %s %d/%d\n', reg, k, n); end
    end
    rows(end + 1, :) = {reg, n, numel(tplSet), tplChars, mean(detOK), mean(segOK), ...
        charRight / max(1, charTotal), mean(ocrOK), mean(e2eOK)}; %#ok<AGROW>
end

fprintf('\n%-4s %5s %5s  %-9s %-9s %-10s %-11s %-9s\n', 'reg', 'test', 'tpl', ...
    'plateDet', 'segCount', 'charAcc*', 'plateOCR*', 'endToEnd');
for r = 1:size(rows, 1)
    fprintf('%-4s %5d %5d  %8.1f%% %8.1f%% %9.1f%% %10.1f%% %8.1f%%\n', rows{r, 1}, rows{r, 2}, ...
        rows{r, 3}, 100 * [rows{r, 5:9}]);
end
results = cell2table(rows, 'VariableNames', {'Region', 'TestImages', ...
    'TemplateImages', 'TemplateCharacters', 'DetectionRate', ...
    'SegmentationCountRate', 'CharacterAccuracy', 'PlateOCRAccuracy', ...
    'EndToEndAccuracy'});
writetable(results, fullfile(outDir, 'benchmark_results.csv'));
writetable(cell2table(manifest, 'VariableNames', ...
    {'Region', 'Split', 'Image', 'PlateText'}), ...
    fullfile(outDir, 'split_manifest.csv'));
writetable(cell2table(predictions, 'VariableNames', {'Region','Image', ...
    'ExpectedText','PredictedText','DetectionIoU','CropCharacterCount', ...
    'DetectionCorrect','CharacterCountCorrect','TextCorrect'}), ...
    fullfile(outDir, 'predictions.csv'));
fprintf('\ncharAcc: conditional on the ground-truth crop having the correct character count.\n');
fprintf('plateOCR: all ground-truth crops; endToEnd: full detection and reading.\n');
fprintf('Saved metrics and split manifest to %s\n', outDir);
end

function ann = readAnnotations(folder)
txts = dir(fullfile(folder, '*.txt'));
ann = struct('file', {}, 'box', {}, 'text', {});
for k = 1:numel(txts)
    line = strtrim(fileread(fullfile(folder, txts(k).name)));
    parts = strsplit(line, sprintf('\t'));
    if numel(parts) < 6, parts = strsplit(line); end
    if numel(parts) < 6, continue, end
    f = fullfile(folder, parts{1});
    if ~isfile(f), continue, end
    ann(end + 1) = struct('file', f, ...
        'box', str2double(parts(2:5)), 'text', upper(regexprep(parts{6}, '[^A-Za-z0-9]', ''))); %#ok<AGROW>
end
end

function g = cropGray(a)
img = imread(a.file);
if size(img, 3) == 3, img = rgb2gray(img); end
g = imcrop(img, a.box);
end

function v = iou(b1, b2)
x1 = max(b1(1), b2(1)); y1 = max(b1(2), b2(2));
x2 = min(b1(1) + b1(3), b2(1) + b2(3)); y2 = min(b1(2) + b1(4), b2(2) + b2(4));
inter = max(0, x2 - x1) * max(0, y2 - y1);
v = inter / (b1(3) * b1(4) + b2(3) * b2(4) - inter);
end
