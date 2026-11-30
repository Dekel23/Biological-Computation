function results = noma_run_simulation(params)
%NOMA_RUN_SIMULATION  Block 6 - Monte-Carlo BER / SER engine over the SNR sweep.
%
%   results = NOMA_RUN_SIMULATION(params) validates params, then for every
%   point of params.noise.sweep_dB runs frames through
%
%       tx_modem -> channel_model -> rx_modem_frontend -> sic_detector
%
%   until each user has params.sim.minErrors bit errors or
%   params.sim.maxBits bits (and at least params.sim.minFrames frames).
%
%   results fields (K = number of users, nS = number of sweep points)
%     sweep_dB           1 x nS operating points
%     ber, ser           K x nS simulated bit / symbol error rates (NaN = not simulated)
%     bitErrors, bits    K x nS raw counts
%     frames             1 x nS frames simulated per point
%     berTheory          K x nS analytical reference (NOMA_THEORY_BER), NaN if not applicable
%     theoryInfo         text describing the analytical reference
%     theoryOrder        decoding order assumed by the theory
%     chEstNMSE          K x nS E|h_est - h|^2 / E|h|^2
%     chEstNMSE_theory   K x nS LS pilot bound N0 / (Np P_k |h_k|^2) ('pilot' only)
%     firstDecodedFrac   K x nS fraction of frames in which user k was decoded first
%     snapshot           one frame at params.plot.snapshot_dB (for plotting)
%     params             the validated parameter struct
%     elapsed_s          wall-clock time

params  = noma_validate_params(params);
d       = params.derived;
K       = d.K;
sweep   = params.noise.sweep_dB;
nS      = numel(sweep);
sim     = params.sim;
verbose = sim.verbose;

rng(sim.seed, 'twister');

bitErr   = zeros(K, nS);  nBits = zeros(K, nS);
symErr   = zeros(K, nS);  nSym  = zeros(K, nS);
hErr2    = zeros(K, nS);  first = zeros(K, nS);
nFrames  = zeros(1, nS);
done     = false(1, nS);
tStart   = tic;

if verbose
    local_print_header(params);
end

for iS = 1:nS
    while true
        tx        = tx_modem(params);
        [r, chan] = channel_model(tx, params, sweep(iS));
        fe        = rx_modem_frontend(r, params, chan);
        det       = sic_detector(r, fe, params, chan);

        nFrames(iS) = nFrames(iS) + 1;
        for k = 1:K
            bitErr(k, iS) = bitErr(k, iS) + sum(det.bits{k} ~= tx.bits{k});
            nBits(k, iS)  = nBits(k, iS) + numel(tx.bits{k});
            symErr(k, iS) = symErr(k, iS) + sum(abs(det.xHat(:, k) - tx.dataSym(:, k)) > 1e-6);
            nSym(k, iS)   = nSym(k, iS) + d.frame.Nd;
        end
        hErr2(:, iS) = hErr2(:, iS) + (abs(fe.h_est - chan.hEff).^2).';
        first(det.order(1), iS) = first(det.order(1), iS) + 1;

        enoughErrors = all(bitErr(:, iS) >= sim.minErrors);
        enoughBits   = all(nBits(:, iS) >= sim.maxBits);
        if (nFrames(iS) >= sim.minFrames && (enoughErrors || enoughBits)) ...
                || nFrames(iS) >= sim.maxFrames
            break
        end
    end
    done(iS) = true;

    if verbose
        local_print_row(params, sweep(iS), bitErr(:, iS) ./ nBits(:, iS), ...
                        nFrames(iS), first(:, iS) / nFrames(iS));
    end
    if sim.stopAtZeroErrors && all(bitErr(:, iS) == 0) && iS < nS
        if verbose
            fprintf('  No errors for any user: skipping the remaining %d point(s).\n', nS - iS);
        end
        break
    end
end

% ---- Collect results --------------------------------------------------
results.sweep_dB  = sweep;
results.bitErrors = bitErr;
results.bits      = nBits;
results.frames    = nFrames;
results.ber       = bitErr ./ nBits;
results.ser       = symErr ./ nSym;
results.ber(:, ~done) = NaN;
results.ser(:, ~done) = NaN;

results.chEstNMSE = (hErr2 ./ max(nFrames, 1)) ./ (abs(params.channel.h(:)).^2);
results.chEstNMSE(:, ~done) = NaN;
results.chEstNMSE_theory = nan(K, nS);
if strcmp(d.chEstMethod, 'pilot')
    for iS = 1:nS
        N0 = noma_noise_variance(params, sweep(iS));
        results.chEstNMSE_theory(:, iS) = N0 ./ (d.frame.Np * d.P(:) .* abs(params.channel.h(:)).^2);
    end
end
results.firstDecodedFrac = first ./ max(nFrames, 1);
results.firstDecodedFrac(:, ~done) = NaN;

[results.berTheory, results.theoryInfo, results.theoryOrder] = noma_theory_ber(params, sweep);

results.snapshot  = local_snapshot(params);
results.params    = params;
results.elapsed_s = toc(tStart);

if verbose
    fprintf('  Theory : %s\n', results.theoryInfo);
    fprintf('  Done in %.1f s.\n\n', results.elapsed_s);
end
end

% ======================================================================
function snap = local_snapshot(params)
% One frame at the snapshot operating point, kept for the plots.
tx        = tx_modem(params);
[r, chan] = channel_model(tx, params, params.plot.snapshot_dB);
fe        = rx_modem_frontend(r, params, chan);
det       = sic_detector(r, fe, params, chan);

snap.sweep_dB = params.plot.snapshot_dB;
snap.r        = r;
snap.rk       = chan.rk;
snap.hEff     = chan.hEff;
snap.h_est    = fe.h_est;
snap.det      = det;
snap.dataSym  = tx.dataSym;
end

function local_print_header(params)
d = params.derived;
fmtv = @(v) strjoin(arrayfun(@(x) sprintf('%.3g', x), v, 'UniformOutput', false), ' ');
fprintf('\n=== Uplink PD-NOMA link simulation (%d users) ===\n', d.K);
fprintf('  Modulation   : %s\n', strjoin(d.modNames, ' / '));
fprintf('  Powers P_k   : [%s]  (%s mode)\n', fmtv(d.P), d.powerMode);
fprintf('  Channels     : %s, |h| = [%s], angle(h) = [%s] deg\n', strjoin(d.channelModels, '/'), ...
        fmtv(abs(params.channel.h)), fmtv(angle(params.channel.h) * 180 / pi));
if params.offsets.enable
    fprintf('  Offsets      : delays [%s] samples, phases [%s] deg\n', fmtv(d.delay), fmtv(d.phase * 180 / pi));
else
    fprintf('  Offsets      : disabled\n');
end
if strcmp(d.chEstMethod, 'pilot')
    fprintf('  Channel est. : LS, TDM Zadoff-Chu pilots (Np = %d, guard = %d)\n', d.frame.Np, d.frame.Ng);
else
    fprintf('  Channel est. : %s\n', d.chEstMethod);
end
fprintf('  SIC          : order %s (nominal [%s]), zeta = %g\n', d.sicOrderMode, fmtv(d.decodeOrder), params.sic.zeta);
fprintf('  Noise        : %s sweep, %s-referenced, %s calibration\n', d.sweepType, d.noiseReference, d.noiseCalibration);
fprintf('  Pulse        : RRC beta = %g, span = %d, sps = %d (%s)\n', params.pulse.beta, ...
        params.pulse.span, params.pulse.sps, d.rrcSource);
fprintf('  Frame        : %d data + %d pilot-region symbols per user\n', d.frame.Nd, d.frame.pilotRegionLength);
fprintf('  ------------------------------------------------------------\n');
hdr = sprintf('  %9s', [d.sweepType '[dB]']);
for k = 1:d.K, hdr = [hdr, sprintf(' | BER U%d    ', k)]; end %#ok<AGROW>
fprintf('%s | frames | decoded first (U1..UK)\n', hdr);
end

function local_print_row(params, x, ber, frames, firstFrac)
row = sprintf('  %9.2f', x);
for k = 1:params.derived.K, row = [row, sprintf(' | %10.3e', ber(k))]; end %#ok<AGROW>
fprintf('%s | %6d | %s\n', row, frames, ...
        strjoin(arrayfun(@(v) sprintf('%.2f', v), firstFrac(:).', 'UniformOutput', false), ' '));
end
