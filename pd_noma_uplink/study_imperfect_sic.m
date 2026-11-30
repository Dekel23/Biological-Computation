%% STUDY_IMPERFECT_SIC  Effect of the residual-interference factor zeta on the SIC receiver.
%
%   Re-runs the default configuration for several values of
%   params.sic.zeta. The user decoded first does not depend on zeta. The
%   user decoded second sees a residual sqrt(zeta)*h_1*s_1(t) and degrades
%   towards an error floor as zeta grows.

clear; close all;

base = noma_config();
base.sim.maxBits      = 5e5;
base.sim.verbose      = false;
base.plot.enable      = false;
base.noise.sweep_dB   = 0:2:30;
zetas = [0 0.005 0.02 0.05 0.1];

res = cell(size(zetas));
for i = 1:numel(zetas)
    p = base;
    p.sic.zeta = zetas(i);
    res{i} = noma_run_simulation(p);
    fprintf('zeta = %-6g done in %5.1f s\n', zetas(i), res{i}.elapsed_s);
end

% ---- Plot: BER of the second-decoded user, one curve per zeta -----------
k2 = res{1}.theoryOrder(2);           % user decoded second (nominal order)
k1 = res{1}.theoryOrder(1);
x  = res{1}.sweep_dB;
% Sequential single-hue ramp (light -> dark = more residual interference),
% in User 2's hue from the main plots.
light = [252 196 160] / 255;  dark = [140 52 8] / 255;
ramp  = light + (dark - light) .* linspace(0, 1, numel(zetas)).';

figure('Name', 'PD-NOMA: imperfect SIC', 'Color', 'w');
ax = axes;  hold(ax, 'on');
hL = {};  lab = {};
for i = 1:numel(zetas)
    th = res{i}.berTheory(k2, :);  th(th <= 0) = NaN;
    b  = res{i}.ber(k2, :);        b(b <= 0)   = NaN;
    hL{end + 1} = plot(ax, x, b, 'o', 'Color', ramp(i, :), 'MarkerFaceColor', 'w', ...
        'MarkerSize', 6, 'LineWidth', 1.5); %#ok<SAGROW>
    plot(ax, x, th, '-', 'Color', ramp(i, :), 'LineWidth', 1.5);
    lab{end + 1} = sprintf('U%d, \\zeta = %g', k2, zetas(i)); %#ok<SAGROW>
end
b1 = res{1}.ber(k1, :);  b1(b1 <= 0) = NaN;
hL{end + 1} = plot(ax, x, b1, 's-', 'Color', [37 125 224] / 255, 'MarkerFaceColor', 'w', 'LineWidth', 1.5);
lab{end + 1} = sprintf('U%d (decoded first, independent of \\zeta)', k1);
set(ax, 'YScale', 'log');  grid(ax, 'on');  box(ax, 'on');
ylim(ax, [1e-6 1]);
xlabel(ax, 'E_b/N_0 [dB]   (avg. received energy per aggregate data bit)');
ylabel(ax, 'Bit error rate');
title(ax, 'Imperfect SIC: markers = simulation, lines = genie-aided theory');
legend(ax, [hL{:}], lab, 'Location', 'southwest');
