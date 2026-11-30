function figs = noma_plot_results(results)
%NOMA_PLOT_RESULTS  Block 7 - Figures for a NOMA_RUN_SIMULATION result.
%
%   figs = NOMA_PLOT_RESULTS(results) draws
%     1. BER vs. the sweep variable per user (simulation markers, theory lines)
%     2. a signal snapshot: received waveform components and constellations
%        before and after SIC
%     3. channel-estimation NMSE vs. the sweep variable ('pilot' estimation only)
%   and returns the figure handles. If params.plot.saveDir is non-empty the
%   figures are also saved there as PNG files.

params = results.params;
d      = params.derived;
K      = d.K;
x      = results.sweep_dB;
fin    = isfinite(x);

% Categorical palette (fixed order, one hue per user; never cycled).
pal = [ 37 125 224;  244 114  48;    0 184 148;  242 166   0; ...
       238 127 172;    0 138  23;  106  76 226;  236  70  71] / 255;
if K > size(pal, 1)
    error('noma:plot', 'Plotting supports up to %d users.', size(pal, 1));
end
markers = {'o', 's', '^', 'd', 'v', '>', '<', 'p'};
inkSoft = [0.45 0.45 0.45];
names   = local_user_names(K);
xLabel  = local_axis_label(d);
figs    = {};

%% Figure 1 - BER per user ------------------------------------------------
f1 = figure('Name', 'PD-NOMA: BER', 'Color', 'w');
ax = axes('Parent', f1);
hold(ax, 'on');
hL = {};  lab = {};
stageOf = zeros(1, K);
stageOf(results.theoryOrder) = 1:K;
for k = 1:K
    th    = results.berTheory(k, :);
    hasTh = any(isfinite(th(fin)) & th(fin) > 0);
    if hasTh
        thp = th;  thp(thp <= 0) = NaN;
        hL{end + 1} = plot(ax, x(fin), thp(fin), '-', 'Color', pal(k, :), 'LineWidth', 1.5); %#ok<AGROW>
        if stageOf(k) == 1
            lab{end + 1} = sprintf('%s - theory (exact)', names{k}); %#ok<AGROW>
        else
            lab{end + 1} = sprintf('%s - theory (genie-aided SIC)', names{k}); %#ok<AGROW>
        end
        simStyle = 'none';
    else
        simStyle = '-';
    end
    b = results.ber(k, :);  b(b <= 0) = NaN;
    hL{end + 1} = plot(ax, x(fin), b(fin), 'LineStyle', simStyle, 'Marker', markers{k}, ...
        'MarkerSize', 7, 'Color', pal(k, :), 'MarkerFaceColor', 'w', 'LineWidth', 1.5); %#ok<AGROW>
    lab{end + 1} = sprintf('%s - simulation', names{k}); %#ok<AGROW>
end
set(ax, 'YScale', 'log');
grid(ax, 'on');  box(ax, 'on');
vals = [results.ber(:); results.berTheory(:)];
vals = vals(isfinite(vals) & vals > 0);
if ~isempty(vals)
    ylim(ax, [max(10^floor(log10(min(vals))), 1e-8), 1]);
end
if any(fin), xlim(ax, [min(x(fin)), max(x(fin))]); end
xlabel(ax, xLabel);
ylabel(ax, 'Bit error rate');
title(ax, sprintf('Uplink PD-NOMA with SIC: %s, P = [%s], \\zeta = %g, CSI: %s', ...
    strjoin(d.modNames, ' / '), local_vec(d.P), params.sic.zeta, d.chEstMethod));
legend(ax, [hL{:}], lab, 'Location', 'southwest');
figs{end + 1} = f1;

%% Figure 2 - Signal snapshot ---------------------------------------------
snap = results.snapshot;
det  = snap.det;
nC   = 1 + 2 * (K - 1);
f2   = figure('Name', 'PD-NOMA: signal snapshot', 'Color', 'w');

% (a) Received waveform components over a few data symbols
axW = subplot(2, nC, 1:nC);
hold(axW, 'on');
nShow = 16;
n0  = d.groupDelay + (d.frame.dataIdx(1) - 1) * params.pulse.sps + 1;
idx = n0:min(n0 + nShow * params.pulse.sps, numel(snap.r));
t   = (idx - n0) / params.pulse.sps;
hW  = {plot(axW, t, real(snap.r(idx)), '-', 'Color', inkSoft, 'LineWidth', 1)};
labW = {'Re\{r(t)\}'};
for k = 1:K
    hW{end + 1} = plot(axW, t, real(snap.rk(idx, k)), '-', 'Color', pal(k, :), 'LineWidth', 1.5); %#ok<AGROW>
    labW{end + 1} = sprintf('Re\\{h_%d s_%d(t)\\}', k, k); %#ok<AGROW>
end
grid(axW, 'on');  box(axW, 'on');
xlim(axW, [0, t(end)]);
xlabel(axW, 't / T_s  (from the first data symbol)');
ylabel(axW, 'Amplitude');
title(axW, sprintf('Received superposition r(t) and its components at %s = %g dB', local_sweep_name(d), snap.sweep_dB));
legend(axW, [hW{:}], labW, 'Location', 'eastoutside');

% (b) Constellations: stage-1 input, then each later user before / after SIC
panels = struct('z', {}, 'user', {}, 'ttl', {});
k1 = det.order(1);
panels(end + 1) = struct('z', det.stage(1).zEq, 'user', k1, ...
    'ttl', sprintf('Stage 1: rx / (h_%d sqrt(P_%d))', k1, k1));
for s = 2:K
    ks = det.order(s);
    panels(end + 1) = struct('z', det.zEqPreSIC(:, ks), 'user', ks, ...
        'ttl', sprintf('U%d without SIC', ks)); %#ok<AGROW>
    panels(end + 1) = struct('z', det.stage(s).zEq, 'user', ks, ...
        'ttl', sprintf('U%d after SIC (\\zeta = %g)', ks, params.sic.zeta)); %#ok<AGROW>
end
for i = 1:numel(panels)
    axC = subplot(2, nC, nC + i);
    hold(axC, 'on');
    z   = panels(i).z;
    sel = unique(round(linspace(1, numel(z), min(numel(z), params.plot.maxPoints))));
    plot(axC, real(z(sel)), imag(z(sel)), '.', 'MarkerSize', 5, 'Color', pal(panels(i).user, :));
    X = noma_qam_constellation(d.M(panels(i).user));
    plot(axC, real(X), imag(X), '+', 'Color', [0.1 0.1 0.1], 'MarkerSize', 9, 'LineWidth', 1.5);
    lim = 1.15 * max([abs(real(z(sel))); abs(imag(z(sel))); 1]);
    axis(axC, [-lim lim -lim lim]);
    axis(axC, 'square');
    grid(axC, 'on');  box(axC, 'on');
    xlabel(axC, 'In-phase');  ylabel(axC, 'Quadrature');
    title(axC, panels(i).ttl);
end
figs{end + 1} = f2;

%% Figure 3 - Channel-estimation NMSE ------------------------------------
if strcmp(d.chEstMethod, 'pilot')
    f3 = figure('Name', 'PD-NOMA: channel estimation', 'Color', 'w');
    ax3 = axes('Parent', f3);
    hold(ax3, 'on');
    hN = {};  labN = {};
    for k = 1:K
        hN{end + 1} = plot(ax3, x(fin), 10 * log10(results.chEstNMSE_theory(k, fin)), '-', ...
            'Color', pal(k, :), 'LineWidth', 1.5); %#ok<AGROW>
        labN{end + 1} = sprintf('%s - LS bound N_0/(N_p P_%d |h_%d|^2)', names{k}, k, k); %#ok<AGROW>
        hN{end + 1} = plot(ax3, x(fin), 10 * log10(results.chEstNMSE(k, fin)), 'LineStyle', 'none', ...
            'Marker', markers{k}, 'MarkerSize', 7, 'Color', pal(k, :), 'MarkerFaceColor', 'w', ...
            'LineWidth', 1.5); %#ok<AGROW>
        labN{end + 1} = sprintf('%s - simulation', names{k}); %#ok<AGROW>
    end
    grid(ax3, 'on');  box(ax3, 'on');
    if any(fin), xlim(ax3, [min(x(fin)), max(x(fin))]); end
    xlabel(ax3, xLabel);
    ylabel(ax3, 'Channel-estimate NMSE [dB]');
    title(ax3, sprintf('LS channel estimation, N_p = %d TDM pilots per user', d.frame.Np));
    legend(ax3, [hN{:}], labN, 'Location', 'southwest');
    figs{end + 1} = f3;
end

%% Optional export ----------------------------------------------------------
if ~isempty(params.plot.saveDir)
    if ~exist(params.plot.saveDir, 'dir'), mkdir(params.plot.saveDir); end
    fileNames = {'noma_ber.png', 'noma_snapshot.png', 'noma_chest_nmse.png'};
    for i = 1:numel(figs)
        print(figs{i}, fullfile(params.plot.saveDir, fileNames{i}), '-dpng', '-r150');
    end
end
end

% ======================================================================
function names = local_user_names(K)
names = arrayfun(@(k) sprintf('User %d', k), 1:K, 'UniformOutput', false);
if K == 2
    names = {'User 1 (near)', 'User 2 (far)'};
end
end

function s = local_sweep_name(d)
if strcmp(d.sweepType, 'EbN0'), s = 'E_b/N_0'; else, s = 'E_s/N_0'; end
end

function s = local_axis_label(d)
switch [d.sweepType '-' d.noiseReference]
    case 'EbN0-rx', s = 'E_b/N_0 [dB]   (avg. received energy per aggregate data bit)';
    case 'EbN0-tx', s = 'E_b/N_0 [dB]   (transmit energy per aggregate data bit)';
    case 'SNR-rx',  s = 'E_s/N_0 [dB]   (avg. received composite SNR)';
    case 'SNR-tx',  s = 'Transmit SNR  P_T/N_0 [dB]';
end
end

function s = local_vec(v)
s = strjoin(arrayfun(@(x) sprintf('%.3g', x), v, 'UniformOutput', false), ' ');
end
