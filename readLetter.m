function [letter, score, detail] = readLetter(snap, templates)
%READLETTER Match one glyph against a template file or prepared model.
%   READLETTER(SNAP) reads NewTemplates.mat. READLETTER(SNAP, FILE) reads
%   FILE afresh; READLETTER(SNAP, MODEL) uses loadCharacterTemplates' snapshot.
%   SCORE and DETAIL.scores are matching scores, not probabilities.
%   Logical input has white foreground. Both polarities of grayscale/RGB
%   input are checked. Empty or flat unmatched images return '?'.
if nargin < 2, templates = 'NewTemplates.mat'; end
if isstruct(templates), model = templates; else, model = loadCharacterTemplates(templates); end
letter = '?'; score = -Inf;
detail = struct('labels',model.Classes,'scores',-inf(1,numel(model.Classes)));
if isempty(snap) || isempty(model.Labels), return, end
if size(snap,3)==3, snap = rgb2gray(snap); end
if islogical(snap)
    masks = {snap};
else
    mask = imbinarize(snap); masks = {mask,~mask};
end
for m = 1:numel(masks)
    glyph = normalizeCharacter(masks{m},model.TemplateSize);
    pixels = double(glyph(:));
    centred = pixels-mean(pixels);
    n = norm(centred);
    if n==0, continue, end
    correlation = (centred/n)'*model.Centred;
    distances = reshape(min(4,bwdist(glyph)),[],1);
    forward = (pixels'*model.Distances)/max(1,sum(pixels));
    reverse = (distances'*model.Pixels)./max(1,model.InkCounts);
    matches = correlation-0.3*(forward+reverse)/2;
    for c = 1:numel(model.Classes)
        values = sort(matches(model.Labels==model.Classes(c)),'descend');
        value = mean(values(1:min(2,numel(values))));
        detail.scores(c) = max(detail.scores(c),value);
    end
end
[score,index] = max(detail.scores);
if isfinite(score), letter = model.Classes(index); end
end
