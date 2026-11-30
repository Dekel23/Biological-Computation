%% STUDY_POWER_ALLOCATION  BER of both users vs. the power split alpha_1 at fixed transmit SNR.
%
%   The noise is referenced to the total transmit power (noise.reference =
%   'tx', sweepType = 'SNR'), so N0 stays fixed while alpha changes. A
%   larger alpha_1 gives the first-decoded user more margin over the
%   interference but leaves less power for the second user: the classic
%   PD-NOMA power-allocation trade-off. For small alpha_1 the simulated
%   User 2 BER sits well above its genie-aided bound: User 1's symbol errors
%   are re-modulated and subtracted wrongly (SIC error propagation), which
%   shifts the best alpha_1 compared with what the bound alone suggests.

clear; close all;

base = noma_config();
base.noise.reference = 'tx';
base.noise.sweepType = 'SNR';
base.noise.sweep_dB  = 20;        % transmit SNR P_T/N0 [dB]
base.sim.maxBits     = 5e5;
base.sim.minErrors   = 100;
base.sim.verbose     = false;
base.plot.enable     = false;

alpha1 = 0.55:0.05:0.95;
K      = 2;
ber    = nan(K, numel(alpha1));
berTh  = nan(K, numel(alpha1));
for i = 1:numel(alpha1)
    p = base;
    p.power.alpha = [alpha1(i), 1 - alpha1(i)];
    r = noma_run_simulation(p);
    ber(:, i)   = r.ber(:, 1);
    berTh(:, i) = r.berTheory(:, 1);
    fprintf('alpha_1 = %.2f : BER U1 = %.3e, BER U2 = %.3e\n', alpha1(i), ber(1, i), ber(2, i));
end

pal = [37 125 224; 244 114 48] / 255;
mk  = {'o', 's'};
nm  = {'User 1 (near)', 'User 2 (far)'};
figure('Name', 'PD-NOMA: power allocation', 'Color', 'w');
ax = axes;  hold(ax, 'on');
hL = {};  lab = {};
for k = 1:K
    b = ber(k, :);  b(b <= 0) = NaN;
    t = berTh(k, :); t(t <= 0) = NaN;
    hL{end + 1} = plot(ax, alpha1, t, '-', 'Color', pal(k, :), 'LineWidth', 1.5); %#ok<SAGROW>
    lab{end + 1} = [nm{k} ' - theory']; %#ok<SAGROW>
    hL{end + 1} = plot(ax, alpha1, b, mk{k}, 'Color', pal(k, :), 'MarkerFaceColor', 'w', ...
        'MarkerSize', 7, 'LineWidth', 1.5); %#ok<SAGROW>
    lab{end + 1} = [nm{k} ' - simulation']; %#ok<SAGROW>
end
set(ax, 'YScale', 'log');  grid(ax, 'on');  box(ax, 'on');
ylim(ax, [1e-6 0.5]);
xlabel(ax, '\alpha_1  (\alpha_2 = 1 - \alpha_1)');
ylabel(ax, 'Bit error rate');
title(ax, {sprintf('Power allocation at transmit SNR P_T/N_0 = %g dB', base.noise.sweep_dB), ...
           'User 2 simulation includes SIC error propagation; its theory is the genie bound'});
legend(ax, [hL{:}], lab, 'Location', 'southeast');
