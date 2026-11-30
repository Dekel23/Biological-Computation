function det = sic_detector(r, fe, params, chan)
%SIC_DETECTOR  Block 5 - Successive interference cancellation multi-user detector.
%
%   det = SIC_DETECTOR(r, fe, params, chan) detects all users from the
%   received waveform r, given the front-end output fe of RX_MODEM_FRONTEND.
%
%   Order: 'auto' decodes in descending estimated received power
%   |h_est_k|^2 P_k (the strongest user first, others treated as noise);
%   a fixed permutation in params.sic.order overrides this. Each stage:
%
%     1. z_k   = matched-filter samples of the current residual at user k's timing
%     2. zEq   = z_k / (h_est_k sqrt(P_k))          one-tap equaliser + power de-scaling
%     3. xHat  = Gray hard decision -> bits_k
%     4. r_res = r_res - (1 - sqrt(zeta)) * h_est_k * sqrt(P_k) * [g * frame(xHat)](t - tau_k)
%
%   Cancellation is done on the waveform, so it also works with per-user
%   timing offsets. The known pilots are cancelled together with the
%   detected data. zeta is the residual interference power fraction
%   (0 = ideal SIC, 1 = no cancellation). Wrong decisions in step 3 are
%   re-modulated and subtracted as they are, so error propagation is
%   modelled.
%
%   Outputs
%     det.order       1 x K decoding order used for this frame
%     det.bits{k}     detected bits of user k
%     det.xHat        Nd x K decided symbols
%     det.zEqPreSIC   Nd x K equalised samples taken from r (no cancellation)
%     det.stage(s)    .user and .zEq (equalised samples that stage s detected from)

d    = params.derived;
K    = d.K;
P    = d.P;
sps  = params.pulse.sps;
Nd   = d.frame.Nd;
cancelGain = 1 - sqrt(params.sic.zeta);

% ---- Decoding order ---------------------------------------------------
if strcmp(d.sicOrderMode, 'auto')
    [~, order] = sort(abs(fe.h_est).^2 .* P, 'descend');
else
    order = d.decodeOrder;
end

det.order     = order;
det.bits      = cell(1, K);
det.xHat      = complex(zeros(Nd, K));
det.zEqPreSIC = fe.zData ./ (fe.h_est .* sqrt(P));
det.stage     = struct('user', num2cell(order), 'zEq', cell(1, K));

% ---- Successive detection and cancellation ----------------------------
resid = r(:);
for s = 1:K
    k = order(s);

    % 1) Symbol-rate samples of the current residual for user k
    if s == 1
        zk = fe.zData(:, k);                    % reuse the front-end output
    else
        feS = rx_modem_frontend(resid, params, chan, k, false);
        zk  = feS.zData(:, k);
    end

    % 2) Equalise and 3) detect
    zEq = zk / (fe.h_est(k) * sqrt(P(k)));
    [det.bits{k}, det.xHat(:, k)] = noma_qam_demod(zEq, d.M(k));
    det.stage(s).zEq = zEq;

    % 4) Reconstruct user k's received waveform and cancel it
    if s < K && cancelGain > 0
        symFrame = noma_build_frame(det.xHat(:, k), k, params);
        sHat     = sqrt(P(k)) * noma_pulse_shape(symFrame, d.rrc, sps);
        rHat     = fe.h_est(k) * noma_apply_delay(sHat, chan.delay(k), numel(resid));
        resid    = resid - cancelGain * rHat;
    end
end
end
