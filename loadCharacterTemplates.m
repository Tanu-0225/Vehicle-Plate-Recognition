function model = loadCharacterTemplates(file)
%LOADCHARACTERTEMPLATES Prepare a reusable snapshot of a template file.
%   Pass MODEL to readLetter or readPlate to avoid loading it per glyph.
%   Reading from a filename always loads the current contents of that file.
if nargin < 1, file = 'NewTemplates.mat'; end
if ~isfile(file)
    error('readLetter:noTemplates', ...
        '%s not found. Build it with createTemplates or createPlateTemplates.', file);
end
data = load(file);
if ~isfield(data,'NewTemplates') || ~iscell(data.NewTemplates) || isempty(data.NewTemplates)
    error('readLetter:badTemplates','%s needs a non-empty NewTemplates cell array.',file);
end
templates = data.NewTemplates(:)';
outSize = size(templates{1});
for k = 1:numel(templates)
    t = templates{k};
    if ~(isnumeric(t) || islogical(t)) || isempty(t) || ~ismatrix(t) || ...
            ~isequal(size(t),outSize) || ~isreal(t) || any(~isfinite(t(:)))
        error('readLetter:badTemplates', ...
            '%s must contain non-empty, finite 2-D templates of equal size.',file);
    end
end
if isfield(data,'TemplateLabels')
    labels = char(data.TemplateLabels); labels = labels(:)';
else
    labels = ['AABBCDDEFGHIJKLMNOOPPQQRRSTUVWXYZ' '123445666788999'];
    labels(end+1:numel(templates)) = '0';
end
if numel(labels) ~= numel(templates)
    error('readLetter:labelMismatch','%d templates but %d labels in %s.', ...
        numel(templates),numel(labels),file);
end
pixels = zeros(prod(outSize),numel(templates));
distances = zeros(size(pixels));
for k = 1:numel(templates)
    t = double(templates{k});
    if ~islogical(templates{k}) && max(t(:)) > min(t(:))
        t = imbinarize(mat2gray(t));
    end
    pixels(:,k) = t(:);
    distances(:,k) = reshape(min(4,bwdist(logical(t))),[],1);
end
centred = pixels - mean(pixels,1);
norms = sqrt(sum(centred.^2,1));
valid = norms > 0;
pixels = pixels(:,valid); distances = distances(:,valid); labels = labels(valid);
centred = centred(:,valid) ./ norms(valid);
model = struct('TemplateSize',outSize,'Labels',labels,'Classes',unique(labels), ...
    'Pixels',pixels,'Centred',centred,'Distances',distances, ...
    'InkCounts',sum(pixels,1),'TrainingPlates',{{}});
if isfield(data,'TrainingPlates')
    model.TrainingPlates = cellstr(string(data.TrainingPlates));
end
end
