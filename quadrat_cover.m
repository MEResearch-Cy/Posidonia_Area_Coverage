%% quadrat_cover.m
% Estimate % cover of seagrass (dark canopy) over sand in photo-quadrats.
% Uses core MATLAB only (no Image Processing Toolbox needed). R2020a or later.
%
% When you run it, a file dialog opens: select one photo, or several
% (Cmd/Ctrl-click or Shift-click, or Cmd/Ctrl-A for all). The photos are then
% processed one after another; each window shows the file name.
%
% For each photo:
%   1. You click the 4 corners of the quadrat frame (TL, TR, BR, BL).
%   2. The photo is straightened to a true square (projective transform).
%   3. Each pixel is called seagrass if its blurred blue channel is below an
%      Otsu threshold (sand is bright blue, canopy is dark), else sand.
%   4. Frame bars and internal grid lines are masked out of all counts.
%   5. % cover is computed for the whole quadrat and for each grid cell.
%   6. Random points are placed on unmasked pixels and pre-labelled from the
%      pixel classification; click any point to flip its label
%      (seagrass <-> sand) by eye. Press Enter when done.
%   7. A figure, a points CSV per photo and a summary CSV are saved in a
%      'quadrat_results' folder next to the photos.
%
% Notes
% - Living and dead (detached) leaves are both dark, so the automatic
%   classification counts canopy + litter. Use the point review to fix this.
% - Shaded sand under the canopy can be called seagrass; check by eye.
% - This is plan-view canopy cover, not rooted area.

clear; close all;

%% ---------------- Settings ----------------
N             = 1000;   % side of the straightened quadrat, pixels
nGrid         = 3;      % grid cells per side (3 = 3x3 sub-squares); 1 = none
nPoints       = 100;    % random points per quadrat
blurSigma     = 3;      % Gaussian blur before thresholding, pixels
frameBand     = 12;     % pixels masked along the outer frame
gridHalfWidth = 8;      % half-width (px) masked along internal grid lines
seed          = 42;     % random seed for point placement
reviewPoints  = true;   % false = skip the click-to-correct step

%% ---------------- Choose photos ----------------
[fileNames, imgFolder] = uigetfile( ...
    {'*.jpg;*.jpeg;*.JPG;*.JPEG;*.png;*.PNG;*.tif;*.tiff', 'Images'}, ...
    'Select quadrat photo(s)', 'MultiSelect', 'on');
if isequal(fileNames, 0), return; end
if ischar(fileNames), fileNames = {fileNames}; end
fprintf('%d photo(s) selected.\n', numel(fileNames));

outFolder = fullfile(imgFolder, 'quadrat_results');
if ~exist(outFolder, 'dir'), mkdir(outFolder); end

summary = struct([]);

%% ---------------- Loop over photos ----------------
for f = 1:numel(fileNames)
    name = fileNames{f};
    [~, base] = fileparts(name);
    I = toDouble(imread(fullfile(imgFolder, name)));
    if size(I, 3) < 3
        warning('%s is not an RGB image; skipped.', name); continue;
    end
    I = I(:, :, 1:3);

    % --- 1. Click the frame corners
    hf = figure('Name', name, 'NumberTitle', 'off', 'WindowState', 'maximized');
    showImg(gca, I);
    title(sprintf('%s  -  click corners: TOP-LEFT, TOP-RIGHT, BOTTOM-RIGHT, BOTTOM-LEFT', ...
          name), 'Interpreter', 'none');
    [cx, cy] = ginput(4);
    close(hf);

    % --- 2. Straighten to a square
    R = warpToSquare(I, cx, cy, N);

    % --- 3. Classify pixels: Otsu on blurred blue channel
    B   = gaussBlur(R(:, :, 3), blurSigma);
    thr = otsu(B);
    veg = B < thr;                % true = seagrass (dark)

    % --- 4. Mask frame bars and internal grid lines
    valid = true(N);
    valid([1:frameBand, end-frameBand+1:end], :) = false;
    valid(:, [1:frameBand, end-frameBand+1:end]) = false;
    for k = 1:nGrid-1
        g = round(k * N / nGrid);
        valid(g-gridHalfWidth:g+gridHalfWidth, :) = false;
        valid(:, g-gridHalfWidth:g+gridHalfWidth) = false;
    end

    % --- 5. Pixel cover, whole quadrat and per cell
    pixCover  = 100 * mean(veg(valid));
    edges     = round(linspace(0, N, nGrid + 1));
    cellCover = zeros(nGrid);
    for i = 1:nGrid
        for j = 1:nGrid
            rr = edges(i)+1:edges(i+1);
            cc = edges(j)+1:edges(j+1);
            v = valid(rr, cc); s = veg(rr, cc);
            cellCover(i, j) = 100 * mean(s(v));
        end
    end

    % --- 6. Random points, pre-labelled, then optional review by eye
    rng(seed);
    idx  = find(valid);
    pick = idx(randperm(numel(idx), nPoints));
    [py, px] = ind2sub([N N], pick);
    lab = veg(pick);
    autoLab = lab;

    if reviewPoints
        hf = figure('Name', [name ' - review points'], 'NumberTitle', 'off', ...
                    'WindowState', 'maximized');
        ax = gca; showImg(ax, R); hold(ax, 'on');
        hS = plot(ax, nan, nan, 'o', 'MarkerFaceColor', [0.96 0.82 0], ...
                  'MarkerEdgeColor', 'k', 'MarkerSize', 8);
        hO = plot(ax, nan, nan, 'o', 'MarkerFaceColor', 'none', ...
                  'MarkerEdgeColor', 'w', 'LineWidth', 1.5, 'MarkerSize', 8);
        while true
            set(hS, 'XData', px(lab),  'YData', py(lab));
            set(hO, 'XData', px(~lab), 'YData', py(~lab));
            title(ax, sprintf(['%d/%d points on seagrass (yellow). Click a point to flip ' ...
                'its label; press ENTER when done'], sum(lab), nPoints));
            [x, y] = ginput(1);
            if isempty(x), break; end
            [d, k] = min(hypot(px - x, py - y));
            if d < 25, lab(k) = ~lab(k); end
        end
        close(hf);
    end

    k  = sum(lab); n = nPoints; z = 1.96; ph = k / n;
    cen = (ph + z^2/(2*n)) / (1 + z^2/n);                      % Wilson 95% CI
    hw  = z * sqrt(ph*(1-ph)/n + z^2/(4*n^2)) / (1 + z^2/n);
    ptCover = 100 * ph; ciLo = 100 * (cen - hw); ciHi = 100 * (cen + hw);

    % --- 7. Figure
    ov = R; tint = [1 0.82 0];
    for ch = 1:3
        o = ov(:, :, ch);
        o(veg)    = 0.45 * o(veg) + 0.55 * tint(ch);
        o(~valid) = 0.5;
        ov(:, :, ch) = o;
    end

    fig = figure('Color', 'w', 'Position', [100 100 1100 560]);
    tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');

    ax1 = nexttile(tl); showImg(ax1, R); hold(ax1, 'on');
    plot(ax1, px(lab), py(lab), 'o', 'MarkerFaceColor', [0.96 0.82 0], ...
         'MarkerEdgeColor', 'k', 'MarkerSize', 5);
    plot(ax1, px(~lab), py(~lab), 'o', 'MarkerFaceColor', 'none', ...
         'MarkerEdgeColor', 'w', 'LineWidth', 1, 'MarkerSize', 5);
    title(ax1, sprintf('a  Seagrass at %d of %d points (%.0f%%, 95%% CI %.0f-%.0f%%)', ...
          k, n, ptCover, ciLo, ciHi), 'FontWeight', 'normal');

    ax2 = nexttile(tl); showImg(ax2, ov); hold(ax2, 'on');
    ctr = (edges(1:end-1) + edges(2:end)) / 2;
    for i = 1:nGrid
        for j = 1:nGrid
            text(ax2, ctr(j), ctr(i), sprintf('%.0f%%', cellCover(i, j)), ...
                'HorizontalAlignment', 'center', 'FontSize', 11, ...
                'BackgroundColor', 'w', 'Margin', 2);
        end
    end
    title(ax2, sprintf('b  Seagrass pixels (yellow): %.0f%% of quadrat', pixCover), ...
          'FontWeight', 'normal');

    exportgraphics(fig, fullfile(outFolder, [base '_cover.png']), 'Resolution', 200);
    close(fig);

    % --- Save points for this photo
    cls = repmat("sand", n, 1); cls(lab) = "seagrass";
    autoCls = repmat("sand", n, 1); autoCls(autoLab) = "seagrass";
    writetable(table(px, py, autoCls, cls, 'VariableNames', ...
        {'x', 'y', 'auto_class', 'final_class'}), ...
        fullfile(outFolder, [base '_points.csv']));

    % --- Summary row
    s = struct('file', string(name), 'point_cover_pct', ptCover, ...
               'ci95_low', ciLo, 'ci95_high', ciHi, ...
               'points_changed_by_eye', sum(lab ~= autoLab), ...
               'pixel_cover_pct', pixCover, 'otsu_threshold', thr);
    for i = 1:nGrid
        for j = 1:nGrid
            s.(sprintf('cell_r%dc%d_pct', i, j)) = cellCover(i, j);
        end
    end
    cornerNames = {'TL', 'TR', 'BR', 'BL'};
    for c = 1:4
        s.([cornerNames{c} '_x']) = cx(c);
        s.([cornerNames{c} '_y']) = cy(c);
    end
    if isempty(summary), summary = s; else, summary(end+1) = s; end %#ok<AGROW>

    fprintf('%s: points %.0f%% (CI %.0f-%.0f), pixels %.1f%%\n', ...
            name, ptCover, ciLo, ciHi, pixCover);
end

if ~isempty(summary)
    sumFile = fullfile(outFolder, 'quadrat_summary.csv');
    T = struct2table(summary);
    if isfile(sumFile)                       % append to earlier runs
        old = readtable(sumFile, 'TextType', 'string');
        if isequal(sort(old.Properties.VariableNames), sort(T.Properties.VariableNames))
            T = [old; T(:, old.Properties.VariableNames)];
        end
    end
    writetable(T, sumFile);
    fprintf('Results saved in %s\n', outFolder);
end

%% ================= Local functions (core MATLAB only) =================

function D = toDouble(I)
% Convert an image to double in 0-1.
    if isa(I, 'uint8'),  D = double(I) / 255;
    elseif isa(I, 'uint16'), D = double(I) / 65535;
    else, D = double(I); if max(D(:)) > 1, D = D / max(D(:)); end
    end
end

function showImg(ax, I)
% Display an RGB image (0-1) with true aspect ratio and no axes.
    image(ax, I); axis(ax, 'image'); axis(ax, 'off');
end

function R = warpToSquare(I, cx, cy, N)
% Projective warp of the clicked quadrilateral onto an N x N square.
% Solves the homography that maps square coordinates -> photo coordinates,
% then samples the photo at every output pixel (bilinear).
    sq = [0 0; N 0; N N; 0 N];
    A = zeros(8); b = zeros(8, 1);
    for p = 1:4
        x = sq(p, 1); y = sq(p, 2); u = cx(p); v = cy(p);
        A(2*p-1, :) = [x y 1 0 0 0 -u*x -u*y]; b(2*p-1) = u;
        A(2*p,   :) = [0 0 0 x y 1 -v*x -v*y]; b(2*p)   = v;
    end
    h = A \ b;
    [X, Y] = meshgrid((1:N) - 0.5, (1:N) - 0.5);   % output pixel centres
    W  = h(7) * X + h(8) * Y + 1;
    Xs = (h(1) * X + h(2) * Y + h(3)) ./ W;        % photo x for each pixel
    Ys = (h(4) * X + h(5) * Y + h(6)) ./ W;        % photo y for each pixel
    R = zeros(N, N, 3);
    for ch = 1:3
        R(:, :, ch) = interp2(I(:, :, ch), Xs, Ys, 'linear', 0);
    end
end

function B = gaussBlur(A, sigma)
% Separable Gaussian blur, normalised at the edges.
    r = ceil(3 * sigma);
    g = exp(-(-r:r).^2 / (2 * sigma^2)); g = g / sum(g);
    B  = conv2(g(:), g, A, 'same');
    Wt = conv2(g(:), g, ones(size(A)), 'same');
    B  = B ./ Wt;
end

function t = otsu(A)
% Otsu threshold (0-1) from a 256-bin histogram.
    edges = linspace(0, 1, 257);
    h = histcounts(min(max(A(:), 0), 1), edges);
    p = h / sum(h);
    c = (edges(1:end-1) + edges(2:end)) / 2;
    w0 = cumsum(p); m = cumsum(p .* c); mt = m(end);
    sb = (mt * w0 - m).^2 ./ (w0 .* (1 - w0) + 1e-12);
    [~, k] = max(sb);
    t = c(k);
end
