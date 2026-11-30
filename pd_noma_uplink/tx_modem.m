function tx = tx_modem(params)
%TX_MODEM  Block 2 - Per-user bit source, Gray mapper, RRC pulse shaper and power scaling.
%
%   tx = TX_MODEM(params) generates one frame for every user (params must
%   be validated by NOMA_VALIDATE_PARAMS). For user k:
%
%       bits_k --Gray map--> a_k[n] (E|a|^2 = 1) --frame--> [pilot | guard | data]
%              --upsample x sps, RRC g(t)--> * sqrt(P_k) --> s_k(t)
%
%   The users' waveforms are returned separately, before the channel:
%     tx.s(:,1) = s1(t)  (User 1, strong / near)
%     tx.s(:,2) = s2(t)  (User 2, weak / far)
%
%   Outputs
%     tx.bits{k}      data bits of user k (column, Nd*log2(M_k) x 1)
%     tx.dataSym      Nd x K unit-energy data symbols
%     tx.frameSym     Nf x K frame symbols (pilots + data, before power scaling)
%     tx.s            Ns x K transmit waveforms, Ns = Nf*sps + L - 1

d   = params.derived;
K   = d.K;
Nd  = d.frame.Nd;
sps = params.pulse.sps;

tx.bits     = cell(1, K);
tx.dataSym  = complex(zeros(Nd, K));
tx.frameSym = complex(zeros(d.frame.Nf, K));
tx.s        = complex(zeros(d.Ns, K));

for k = 1:K
    tx.bits{k}        = randi([0 1], Nd * d.bitsPerSym(k), 1);   % independent source
    tx.dataSym(:, k)  = noma_qam_mod(tx.bits{k}, d.M(k));        % Gray mapping
    tx.frameSym(:, k) = noma_build_frame(tx.dataSym(:, k), k, params);
    tx.s(:, k)        = sqrt(d.P(k)) * noma_pulse_shape(tx.frameSym(:, k), d.rrc, sps);
end
end
