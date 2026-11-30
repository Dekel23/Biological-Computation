function x = noma_qam_mod(bits, M)
%NOMA_QAM_MOD  Gray-coded, unit-average-energy BPSK / square M-QAM mapper.
%
%   x = NOMA_QAM_MOD(bits, M) maps a column of bits (length a multiple of
%   log2(M)) to a column of complex symbols with E|x|^2 = 1.
%     M = 2      : BPSK, bit 0 -> -1, bit 1 -> +1
%     M = 4^n    : square QAM; the first log2(M)/2 bits of every symbol are
%                  Gray-mapped onto the in-phase PAM levels, the last
%                  log2(M)/2 onto the quadrature levels (MSB first).
%
%   Toolbox-free so that the mapping is identical in MATLAB and Octave and
%   the demapper (NOMA_QAM_DEMOD) is its exact inverse.

k = round(log2(M));
bits = double(bits(:));
if mod(numel(bits), k) ~= 0
    error('noma:qam', 'Number of bits (%d) is not a multiple of log2(M) = %d.', numel(bits), k);
end
B = reshape(bits, k, []);                       % one column per symbol

if M == 2
    x = complex(2 * B(1, :).' - 1, 0);
    return
end

kh = k / 2;                                     % bits per dimension
m  = 2^kh;                                      % PAM levels per dimension
w  = 2.^(kh - 1:-1:0);                          % MSB-first weights
iI = local_gray2bin(w * B(1:kh, :));            % level index 0..m-1
iQ = local_gray2bin(w * B(kh + 1:end, :));
a  = 1 / sqrt(2 * (M - 1) / 3);                 % unit average energy
x  = a * ((2 * iI - (m - 1)) + 1j * (2 * iQ - (m - 1))).';
end

function b = local_gray2bin(g)
% Inverse Gray code: b = g xor (g>>1) xor (g>>2) xor ...
b = g;
s = bitshift(g, -1);
while any(s(:))
    b = bitxor(b, s);
    s = bitshift(s, -1);
end
end
