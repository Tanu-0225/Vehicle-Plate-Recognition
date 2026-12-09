function results = cross_validate_ocr(dataDir, outDir, manifestFile)
%CROSS_VALIDATE_OCR Three-fold OCR validation on development images only.
%   Uses rows marked 'template' in a split manifest, excluding all 'test'
%   rows before loading images. Compares the previous five-template,
%   geometry-selected correlation reader with the current whole-plate model.
%   The default manifest is results/openalpr_split.csv in this repository.
if nargin < 2, outDir = tempname; end
repoDir = fileparts(fileparts(mfilename('fullpath')));
if nargin < 3, manifestFile = fullfile(repoDir,'results','openalpr_split.csv'); end
addpath(repoDir);
if ~isfolder(outDir), mkdir(outDir); end
manifest = readtable(manifestFile);
development = manifest(strcmp(string(manifest.Split),'template'),:);
if isempty(development)
    error('cross_validate_ocr:noDevelopment','Manifest has no template rows.');
end
files = cellstr(string(development.Image));
texts = cellstr(string(development.PlateText));
regions = cellstr(string(development.Region));
plates = cell(1,height(development));
for i = 1:numel(plates)
    file = fullfile(dataDir,files{i});
    [folder,stem] = fileparts(file);
    annotation = strsplit(strtrim(fileread(fullfile(folder,[stem '.txt']))));
    img = imread(file);
    if size(img,3)==3, img = rgb2gray(img); end
    plates{i} = imcrop(img,str2double(annotation(2:5)));
end
oldRng = rng; restoreRng = onCleanup(@() rng(oldRng));
records = cell(0,8);
for region = unique(regions)'
    ids = find(strcmp(regions,region{1}))';
    if numel(ids)<3, error('cross_validate_ocr:tooSmall','Need three development crops per region.'); end
    rng(73); ids = ids(randperm(numel(ids)));
    for fold = 1:3
        validation = ids(mod(0:numel(ids)-1,3)==fold-1);
        training = setdiff(ids,validation,'stable');
        assert(isempty(intersect(training,validation)));
        file = fullfile(outDir,sprintf('%s_fold%d.mat',region{1},fold));
        createPlateTemplates(plates(training),texts(training),file);
        model = loadCharacterTemplates(file);
        baseline = buildBaseline(plates(training),texts(training), ...
            fullfile(outDir,sprintf('%s_fold%d_baseline.mat',region{1},fold)));
        for i = validation
            oldChars = segmentCharacters(plates{i});
            before = cellfun(@(c) baselineLetter(c,baseline),oldChars);
            [after,newChars] = readPlate(plates{i},model);
            records(end+1,:) = {fold,region{1},files{i},texts{i},before,after, ...
                numel(oldChars),numel(newChars)}; %#ok<AGROW>
        end
    end
end
results = cell2table(records,'VariableNames',{'Fold','Region','Image','Expected', ...
    'Before','After','BeforeCount','AfterCount'});
writetable(results,fullfile(outDir,'cross_validation.csv'));
fprintf('Development exact text: %.1f%% -> %.1f%% (%d crops)\n', ...
    100*mean(strcmp(results.Before,results.Expected)), ...
    100*mean(strcmp(results.After,results.Expected)),height(results));
end

function model = buildBaseline(plates,texts,file)
NewTemplates = {}; TemplateLabels = ''; counts = containers.Map();
for i = 1:numel(plates)
    chars = segmentCharacters(plates{i}); text = texts{i};
    if numel(chars)~=numel(text), continue, end
    for j = 1:numel(chars)
        ch = text(j);
        if ~isKey(counts,ch), counts(ch)=0; end
        if counts(ch)>=5, continue, end
        counts(ch)=counts(ch)+1;
        NewTemplates{end+1}=normalizeCharacter(chars{j},[42 24]); %#ok<AGROW>
        TemplateLabels(end+1)=ch; %#ok<AGROW>
    end
end
save(file,'NewTemplates','TemplateLabels');
model=loadCharacterTemplates(file);
end

function letter = baselineLetter(glyph,model)
glyph=double(normalizeCharacter(glyph,model.TemplateSize));
scores=-inf(1,numel(model.Labels));
for k=1:numel(scores)
    value=corr2(reshape(model.Pixels(:,k),model.TemplateSize),glyph);
    if isfinite(value),scores(k)=value;end
end
[score,index]=max(scores);
if isempty(score) || ~isfinite(score),letter='?';else,letter=model.Labels(index);end
end
