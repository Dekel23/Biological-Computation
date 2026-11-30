function [bits, xHat] = noma_qam_demod(y, M)
%NOMA_QAM_DEMOD  Hard-decision Gray demapper for BPSK / square M-QAM.
%
%   [bits, xHat] = NOMA_QAM_DEMOD(y, M) takes equalised, unit-energy-scaled
%   samples y and returns the detected bits (column, same layout as
%   NOMA_QAM_MOD) and the decided constellation points xHat. xHat is what
%   the SIC stage re-modulates and subtracts.

y = y(:);
k = round(log2(M));

if M == 2
    b = double(real(y) > 0);
    bits = b;
    xHat = complex(2 * b - 1, 0);
    return
end

kh = k / 2;
m  = 2^kh;
a  = 1 / sqrt(2 * (M - 1) / 3);

% Nearest PAM level per dimension (minimum-distance slicer)
iI = min(max(round((real(y) / a + (m - 1)) / 2), 0), m - 1);
iQ = min(max(round((imag(y) / a + (m - 1)) / 2), 0), m - 1);

% Level index -> Gray label -> bits (MSB first)
gI = bitxor(iI, bitshift(iI, -1));
gQ = bitxor(iQ, bitshift(iQ, -1));
p  = 2.^(kh - 1:-1:0).';
BI = mod(floor(gI.' ./ p), 2);                  % kh x N
BQ = mod(floor(gQ.' ./ p), 2);
bits = reshape([BI; BQ], [], 1);

xHat = a * ((2 * iI - (m - 1)) + 1j * (2 * iQ - (m - 1)));
end
