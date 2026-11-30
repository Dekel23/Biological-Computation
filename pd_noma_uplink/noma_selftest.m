function ok = noma_selftest()
%NOMA_SELFTEST  Self-checks for the PD-NOMA simulator. Returns true if all pass.
%
%   Checks the Gray mapper, the RRC / matched-filter chain, the noise
%   calibration, a noiseless asynchronous end-to-end run, and Monte-Carlo
%   BER against the analytical reference for several modulation pairs and
%   an imperfect-SIC case. Takes about a minute.

rng(1, 'twister');
nFail = 0;
fprintf('\nPD-NOMA self-test\n-----------------\n');

%% 1) Mapper: round trip, unit energy, Gray property
for M = [2 4 16 64 256]
    k    = log2(M);
    bits = randi([0 1], k * 4000, 1);
    x    = noma_qam_mod(bits, M);
    [b2, xh] = noma_qam_demod(x, M);
    [X, B]   = noma_qam_constellation(M);
    dist = abs(X - X.');
    dmin = min(dist(dist > 1e-9));
    grayOk = true;
    for i = 1:M
        nb = find(abs(dist(i, :) - dmin) < 1e-9);
        grayOk = grayOk && all(sum(B(:, nb) ~= B(:, i), 1) == 1);
    end
    pass = isequal(b2, bits) && max(abs(xh - x)) < 1e-12 ...
           && abs(mean(abs(X).^2) - 1) < 1e-12 && grayOk;
    nFail = nFail + local_report(pass, sprintf('Mapper M = %3d: round trip, E|x|^2 = 1, Gray neighbours', M));
end

%% 2) RRC: unit energy and (near) zero ISI after the matched filter
p  = noma_validate_params(noma_config());
g  = p.derived.rrc;  sps = p.pulse.sps;  L = numel(g);
rc = conv(g, g);
taps = rc(L + (-p.pulse.span:p.pulse.span) * sps);
isi  = max(abs(taps([1:p.pulse.span, p.pulse.span + 2:end])));
pass = abs(norm(g) - 1) < 1e-12 && abs(rc(L) - 1) < 1e-12 && isi < 1e-2;      % truncation residual of a finite-span RRC
nFail = nFail + local_report(pass, sprintf('RRC: unit energy, peak 1, max ISI = %.1e', isi));

%% 3) Noise calibration: measured symbol-rate SNR at the matched filter
p = noma_config();
p.noise.sweepType = 'SNR';  p.noise.sweep_dB = 10;  p.chEst.method = 'perfect';
p = noma_validate_params(p);
tx = tx_modem(p);
[r, chan] = channel_model(tx, p, 10);
yN  = conv(r - chan.r_clean, p.derived.rrc(:));
nV  = var(yN(p.derived.L + (0:p.derived.frame.Nf - 1) * p.pulse.sps));
EsN0 = 10 * log10(p.derived.EsRef / nV);
pm = p;  pm.noise.calibration = 'measured';  pm = noma_validate_params(pm);
[~, chanM] = channel_model(tx, pm, 10);
pass = abs(EsN0 - 10) < 0.15 && abs(chanM.N0 / chan.N0 - 1) < 0.05;
nFail = nFail + local_report(pass, sprintf(['Noise: MF-output Es/N0 = %.2f dB (target 10), ' ...
    'measured/analytic N0 = %.3f'], EsN0, chanM.N0 / chan.N0));

%% 4) Noiseless end-to-end with timing/phase offsets and pilot CSI
p = noma_config();
p.offsets.enable = true;  p.noise.sweep_dB = Inf;
p.sim.verbose = false;    p.sim.maxBits = 4e4;  p.plot.snapshot_dB = Inf;
res = noma_run_simulation(p);
pass = all(res.bitErrors == 0);
nFail = nFail + local_report(pass, 'Noiseless, asynchronous users, pilot CSI: zero bit errors');

%% 5) Monte-Carlo vs. theory (fixed channels, perfect CSI)
cases = { [4 4],  [0.8 0.2], [6 10];
          [16 4], [0.95 0.05], [14 18];
          [2 2],  [0.8 0.2], [4 8] };
for c = 1:size(cases, 1)
    p = noma_config();
    p.mod.M = cases{c, 1};  p.power.alpha = cases{c, 2};  p.noise.sweep_dB = cases{c, 3};
    p.chEst.method = 'perfect';
    p.sim.verbose = false;  p.sim.minErrors = 1e9;  p.sim.maxBits = 6e5;
    p.sim.stopAtZeroErrors = false;
    res = noma_run_simulation(p);
    pass = local_compare(res, 0.15);
    nFail = nFail + local_report(pass, sprintf('Sim vs theory, M = [%d %d], alpha = [%.2f %.2f]: %s', ...
        p.mod.M, p.power.alpha, local_ratio_str(res)));
end

%% 6) Imperfect SIC (zeta > 0) vs. genie-aided theory
p = noma_config();
p.sic.zeta = 0.02;  p.noise.sweep_dB = [10 14];  p.chEst.method = 'perfect';
p.sim.verbose = false;  p.sim.minErrors = 1e9;  p.sim.maxBits = 6e5;
res = noma_run_simulation(p);
pass = local_compare(res, 0.15);
nFail = nFail + local_report(pass, sprintf('Imperfect SIC, zeta = 0.02: %s', local_ratio_str(res)));

%% 7) Rayleigh smoke test: runs and BER falls with SNR
p = noma_config();
p.channel.model = 'rayleigh';  p.frame.numDataSymbols = 200;
p.sim.minFrames = 200;  p.sim.maxBits = 1e5;  p.sim.verbose = false;
p.noise.sweep_dB = [10 30];
w = warning('off', 'noma:fewFrames');
res = noma_run_simulation(p);
warning(w);
pass = all(isnan(res.berTheory(:))) && all(res.ber(:, 2) < res.ber(:, 1));
nFail = nFail + local_report(pass, sprintf('Rayleigh block fading: BER U1 %.2e -> %.2e, U2 %.2e -> %.2e', ...
    res.ber(1, 1), res.ber(1, 2), res.ber(2, 1), res.ber(2, 2)));

%% Summary
ok = (nFail == 0);
if ok
    fprintf('-----------------\nAll checks passed.\n\n');
else
    fprintf('-----------------\n%d check(s) FAILED.\n\n', nFail);
end
end

% ======================================================================
function f = local_report(pass, msg)
if pass, tag = 'PASS'; else, tag = 'FAIL'; end
fprintf('  [%s] %s\n', tag, msg);
f = double(~pass);
end

function pass = local_compare(res, relTol)
% The first decoded user must match the exact theory within a 4-sigma
% binomial interval. Later users must lie at or above the genie bound and
% within relTol of it (error propagation makes the simulation slightly worse).
order = res.theoryOrder;
pass  = true;
for iS = 1:numel(res.sweep_dB)
    for s = 1:numel(order)
        k  = order(s);
        th = res.berTheory(k, iS);
        bs = res.ber(k, iS);
        n  = res.bits(k, iS);
        tol = 4 * sqrt(th * (1 - th) / n) + 1 / n;
        if s == 1
            pass = pass && abs(bs - th) <= tol;
        else
            pass = pass && bs >= th - tol && bs <= th * (1 + relTol) + tol;
        end
    end
end
end

function s = local_ratio_str(res)
s = sprintf('sim/theory = [%s]', strjoin(arrayfun(@(v) sprintf('%.2f', v), ...
    res.ber(:).' ./ res.berTheory(:).', 'UniformOutput', false), ' '));
end
