function fe = rx_modem_frontend(r, params, chan, userSet, doEstimate)
%RX_MODEM_FRONTEND  Block 4 - Matched RRC filter, symbol-rate sampling, channel estimation.
%
%   fe = RX_MODEM_FRONTEND(r, params, chan) filters the received waveform
%   with the matched RRC filter, samples it at the symbol rate for every
%   user (compensating the tx + rx group delay and the user's timing
%   offset) and estimates every user's composite channel gain.
%
%   fe = RX_MODEM_FRONTEND(r, params, chan, userSet, doEstimate) processes
%   only the users in userSet; with doEstimate = false no channel estimate
%   is formed (the SIC stages use this to re-sample the residual signal).
%
%   Timing is genie-aided (chan.delay is known; perfect symbol sync). The
%   channel estimate follows params.chEst.method:
%     'perfect' : h_est(k) = chan.hEff(k)
%     'pilot'   : LS on user k's TDM pilot slot,
%                 h_est = p_k' * z_p / (sqrt(P_k) * ||p_k||^2)
%     'given'   : h_est(k) = params.chEst.h_given(k)
%
%   Outputs (columns of users outside userSet are NaN)
%     fe.z      Nf x K symbol-rate matched-filter samples, user k sampled at its own timing
%     fe.zData  Nd x K data part of fe.z
%     fe.h_est  1 x K channel estimates (h1_est, h2_est, ...)

d = params.derived;
K = d.K;
if nargin < 4 || isempty(userSet), userSet = 1:K; end
if nargin < 5, doEstimate = true; end

sps = params.pulse.sps;
fr  = d.frame;

% Matched filter: conj(fliplr(g)) = g for the real, symmetric RRC.
y = conv(r(:), d.rrc(:));

% tx-RRC * rx-RRC = raised cosine whose peak for symbol j (0-based) lies at
% sample j*sps + 2*groupDelay + 1 = j*sps + L, plus the user's delay.
symIdx = d.L + (0:fr.Nf - 1).' * sps;

fe.z     = complex(nan(fr.Nf, K));
fe.h_est = complex(nan(1, K));
for k = userSet
    fe.z(:, k) = y(symIdx + chan.delay(k));
    if doEstimate
        switch d.chEstMethod
            case 'perfect'
                fe.h_est(k) = chan.hEff(k);
            case 'given'
                fe.h_est(k) = d.h_given(k);
            case 'pilot'
                p  = d.pilots(:, k);
                zp = fe.z(fr.pilotIdx{k}, k);
                fe.h_est(k) = (p' * zp) / (sqrt(d.P(k)) * real(p' * p));
        end
    end
end
fe.zData = fe.z(fr.dataIdx, :);
end
