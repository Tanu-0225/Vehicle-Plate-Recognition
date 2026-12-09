function [text, chars, bw, info] = readPlate(plate, templates)
%READPLATE Select a segmentation using geometry and glyph matching.
%   Optional letter/digit and length priors are learned from the model's
%   training transcriptions. They are soft penalties, not fixed formats.
%   No expected test text or character count is accepted by this function.
if nargin < 2, templates = 'NewTemplates.mat'; end
if isstruct(templates), model = templates; else, model = loadCharacterTemplates(templates); end
[chars,bw,info,options] = segmentCharacters(plate);
text = ''; best = -Inf;
info.matchScore = -Inf;
if isempty(options) || isempty(model.Classes), chars = {}; return, end
maxGeometry = max([options.score]);
classes = model.Classes;
digit = isstrprop(classes,'digit');
for k = 1:numel(options)
    n = numel(options(k).chars);
    if n < 4 || n > 12, continue, end
    scores = zeros(numel(classes),n);
    for j = 1:n
        [~,~,details] = readLetter(options(k).chars{j},model);
        scores(:,j) = details.scores(:);
    end
    training = model.TrainingPlates;
    if ~isempty(training)
        lengths = cellfun(@numel,training);
        sameLength = training(lengths==n);
        digitCounts = zeros(1,n);
        for j = 1:numel(sameLength)
            digitCounts = digitCounts+isstrprop(sameLength{j},'digit');
        end
        p = (digitCounts+1)/(numel(sameLength)+2);
        scores(digit,:) = scores(digit,:)+0.1*log(p);
        scores(~digit,:) = scores(~digit,:)+0.1*log(1-p);
        lengthPenalty = 0.1*log((numel(sameLength)+1)/(numel(training)+12));
    else
        lengthPenalty = 0;
    end
    [values,indices] = max(scores,[],1);
    quality = mean(values)+lengthPenalty+0.1*options(k).score/maxGeometry;
    if quality > best
        best = quality;
        text = classes(indices);
        chars = options(k).chars; bw = options(k).bw;
        info = struct('boxes',options(k).boxes,'score',options(k).score, ...
            'matchScore',quality);
    end
end
if ~isfinite(best), chars = {}; end
end
