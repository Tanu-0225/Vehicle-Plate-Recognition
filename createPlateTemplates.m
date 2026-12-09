function createPlateTemplates(plates, texts, outFile)
%CREATEPLATETEMPLATES Learn glyph templates and soft text-pattern priors.
%   PLATES is a cell array of training plate crops; TEXTS supplies their
%   transcriptions. Only training data belongs here. For each crop, choose
%   the highest-scoring threshold candidate with the annotated count.
%   Inference never receives a plate's expected transcription or count.
if nargin < 3, outFile = 'NewTemplates.mat'; end
texts = cellstr(upper(string(texts)));
if ~iscell(plates) || numel(plates) ~= numel(texts)
    error('createPlateTemplates:labels','Supply one transcription per plate crop.');
end
NewTemplates = {}; TemplateLabels = ''; TemplateSources = [];
for i = 1:numel(plates)
    text = texts{i};
    if isempty(text) || ~all(isstrprop(text,'alphanum')) || any(text > 127)
        error('createPlateTemplates:labels','Use non-empty A-Z/0-9 transcriptions.');
    end
    [~,~,~,options] = segmentCharacters(plates{i});
    valid = find(arrayfun(@(o) numel(o.chars)==numel(text), options));
    if isempty(valid), continue, end
    [~,best] = max([options(valid).score]);
    chars = options(valid(best)).chars;
    for j = 1:numel(chars)
        NewTemplates{end+1} = normalizeCharacter(chars{j},[42 24]); %#ok<AGROW>
        TemplateLabels(end+1) = text(j); %#ok<AGROW>
        TemplateSources(end+1) = i; %#ok<AGROW>
    end
end
if isempty(NewTemplates)
    error('createPlateTemplates:empty','No training crop matches its annotated character count.');
end
TrainingPlates = texts;
save(outFile,'NewTemplates','TemplateLabels','TemplateSources','TrainingPlates');
fprintf('Saved %d glyphs from %d/%d training crops to %s\n', ...
    numel(NewTemplates),numel(unique(TemplateSources)),numel(plates),outFile);
end
