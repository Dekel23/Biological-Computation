function [berTh, info, order] = noma_theory_ber(params, sweep_dB)
%NOMA_THEORY_BER  Analytical BER of the SIC receiver (fixed channels, perfect CSI).
%
%   [berTh, info, order] = NOMA_THEORY_BER(params, sweep_dB) returns a
%   K x numel(sweep_dB) matrix of bit error rates, a text note on validity
%   and the decoding order assumed.
%
%   Method: after the one-tap equaliser, the user decoded at stage s sees
%
%       zEq = x_k + sum_j c_j x_j + w,  w ~ CN(0, N0 / (|h_k|^2 P_k)),
%       c_j = h_j sqrt(P_j) / (h_k sqrt(P_k)) for users decoded later, and
%       c_j = sqrt(zeta) h_j sqrt(P_j) / (h_k sqrt(P_k)) for users already
%             cancelled (residual of an otherwise ideal cancellation).
%
%   The interference is discrete, so the BER is the exact average, over
%   every combination of interfering symbols, of the Gray-coded PAM BER of
%   the I and Q rails with a shifted mean (Q functions over the decision
%   regions). This is exact for the first decoded user and a genie-aided
%   lower bound for later users, because the earlier stages are assumed
%   error-free (no error propagation).
%
%   It applies to symbol-synchronous users with deterministic channels
%   ('fixed' for every user, no differential timing offset). Otherwise
%   berTh is NaN and info says why.

d = params.derived;
K = d.K;
if nargin < 2, sweep_dB = params.noise.sweep_dB; end
berTh = nan(K, numel(sweep_dB));

hEff = params.channel.h .* exp(1j * d.phase);
P    = d.P;
M    = d.M;
zeta = params.sic.zeta;

if strcmp(d.sicOrderMode, 'auto')
    [~, order] = sort(abs(hEff).^2 .* P, 'descend');
else
    order = d.decodeOrder;
end

if d.isFading
    info = 'not available: a fading channel model is selected';
    return
end
if any(d.delay ~= d.delay(1))
    info = 'not available: users have different timing offsets (asynchronous NOMA)';
    return
end
info = 'exact for the first decoded user, genie-aided SIC bound for later users (perfect CSI)';

for s = 1:K
    k    = order(s);
    prev = order(1:s - 1);
    next = order(s + 1:K);
    others = [prev, next];
    coef = [sqrt(zeta) * hEff(prev) .* sqrt(P(prev)), hEff(next) .* sqrt(P(next))];
    c    = coef / (hEff(k) * sqrt(P(k)));

    % All interference offsets sum_j c_j x_j (one per symbol combination)
    nComb = prod(M(others));
    if nComb > 2^16
        info = sprintf('not available: %d interference combinations is too many', nComb);
        berTh(:) = NaN;
        return
    end
    off = 0;
    for j = 1:numel(others)
        Xj  = noma_qam_constellation(M(others(j)));
        off = off(:) + c(j) * Xj(:).';
        off = off(:);
    end

    for iS = 1:numel(sweep_dB)
        N0  = noma_noise_variance(params, sweep_dB(iS));
        sig = sqrt(N0 / (abs(hEff(k))^2 * P(k)) / 2);   % per real dimension
        sig = max(sig, 1e-300);
        if M(k) == 2
            berTh(k, iS) = mean(local_pam_ber(2, 1, real(off), sig));
        else
            m = sqrt(M(k));
            a = 1 / sqrt(2 * (M(k) - 1) / 3);
            berTh(k, iS) = mean(0.5 * (local_pam_ber(m, a, real(off), sig) ...
                                     + local_pam_ber(m, a, imag(off), sig)));
        end
    end
end
end

% ======================================================================
function b = local_pam_ber(m, a, off, sig)
% BER of an m-level Gray PAM rail (levels a*(2i-(m-1))) for each mean
% offset in off, with Gaussian noise of standard deviation sig.
kb  = log2(m);
lev = a * (2 * (0:m - 1) - (m - 1));
thr = [-Inf, a * (2 * (1:m - 1) - m), Inf];         % decision thresholds
gl  = bitxor(0:m - 1, bitshift(0:m - 1, -1));        % Gray label of each level
H   = zeros(m);
for i = 1:m
    for j = 1:m
        H(i, j) = sum(dec2bin(bitxor(gl(i), gl(j)), kb) == '1');
    end
end
off = off(:);
b   = zeros(size(off));
s2  = sig * sqrt(2);
for i = 1:m
    mu = lev(i) + off;
    zl = (thr(1:m)     - mu) / s2;                  % N x m lower region edges
    zu = (thr(2:m + 1) - mu) / s2;                  % N x m upper region edges
    b  = b + local_region_prob(zl, zu) * H(i, :).';
end
b = b / (m * kb);
end

function p = local_region_prob(zl, zu)
% P(lo < Y < hi) for Y ~ N(mu, sig^2), with z = (edge - mu) / (sig*sqrt(2)).
% Picks the tail form that avoids cancellation, so small probabilities
% stay accurate.
p = zeros(size(zl));
A = zl >= 0;                     % region entirely above the mean
B = zu <= 0 & ~A;                % region entirely below the mean
C = ~A & ~B;                     % region contains the mean
p(A) = 0.5 * (erfc(zl(A)) - erfc(zu(A)));
p(B) = 0.5 * (erfc(-zu(B)) - erfc(-zl(B)));
p(C) = 1 - 0.5 * erfc(zu(C)) - 0.5 * erfc(-zl(C));
end
