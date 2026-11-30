function [r, chan] = channel_model(tx, params, sweep_dB)
%CHANNEL_MODEL  Block 3 - Per-user flat channels, superposition and calibrated AWGN.
%
%   [r, chan] = CHANNEL_MODEL(tx, params, sweep_dB) passes each user's
%   waveform tx.s(:,k) through its own flat (block-fading) channel and
%   superimposes the results at the shared receiver:
%
%       r(t) = sum_k h_k e^{j phi_k} s_k(t - tau_k) + n(t),   n ~ CN(0, N0)
%
%   For K = 2 without offsets: r(t) = h1*s1(t) + h2*s2(t) + n(t).
%
%   sweep_dB is the operating point, read according to
%   params.noise.sweepType ('EbN0' or 'SNR'); NOMA_NOISE_VARIANCE gives the
%   calibration. sweep_dB = Inf is a noiseless channel.
%
%   Outputs
%     r             Nr x 1 received waveform, Nr = Ns + max(tau)
%     chan.h        1 x K channel realisation for this frame
%     chan.hEff     1 x K composite gain h_k e^{j phi_k} (what the receiver estimates)
%     chan.delay    1 x K integer timing offsets tau_k [samples]
%     chan.N0       noise variance per complex sample
%     chan.rk       Nr x K received components h_k e^{j phi_k} s_k(t - tau_k)
%     chan.r_clean  Nr x 1 noiseless superposition

d  = params.derived;
K  = d.K;
Nr = size(tx.s, 1) + max(d.delay);

% ---- 1) Channel realisation (constant over the frame) -----------------
h = complex(zeros(1, K));
for k = 1:K
    hNom = params.channel.h(k);
    switch d.channelModels{k}
        case 'fixed'
            h(k) = hNom;
        case 'rayleigh'
            h(k) = abs(hNom) * (randn + 1j * randn) / sqrt(2);
        case 'rician'
            Kr   = 10^(d.ricianK_dB(k) / 10);
            los  = sqrt(Kr / (Kr + 1)) * exp(1j * angle(hNom));
            nlos = sqrt(1 / (Kr + 1)) * (randn + 1j * randn) / sqrt(2);
            h(k) = abs(hNom) * (los + nlos);
    end
end
hEff = h .* exp(1j * d.phase);

% ---- 2) Per-user channel + timing offset, superposition ---------------
rk = complex(zeros(Nr, K));
for k = 1:K
    rk(:, k) = hEff(k) * noma_apply_delay(tx.s(:, k), d.delay(k), Nr);
end
r_clean = sum(rk, 2);

% ---- 3) Calibrated complex AWGN ---------------------------------------
if strcmp(d.noiseCalibration, 'measured')
    % Measured energy per symbol over the data field (like awgn 'measured').
    if strcmp(d.noiseReference, 'rx')
        Ps = mean(abs(r_clean(d.dataSampleIdx)).^2);
    else
        Ps = sum(mean(abs(tx.s(d.dataSampleIdx, :)).^2, 1));
    end
    N0 = noma_noise_variance(params, sweep_dB, Ps * params.pulse.sps);
else
    N0 = noma_noise_variance(params, sweep_dB);
end
noise = sqrt(N0 / 2) * (randn(Nr, 1) + 1j * randn(Nr, 1));
r = r_clean + noise;

chan.h       = h;
chan.hEff    = hEff;
chan.delay   = d.delay;
chan.N0      = N0;
chan.rk      = rk;
chan.r_clean = r_clean;
end
