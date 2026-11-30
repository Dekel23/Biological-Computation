function [X, B] = noma_qam_constellation(M)
%NOMA_QAM_CONSTELLATION  All M constellation points and their bit labels.
%
%   [X, B] = NOMA_QAM_CONSTELLATION(M) returns the M x 1 constellation X
%   (symbol index 0..M-1 in natural order of its bit label) and the
%   log2(M) x M label matrix B (MSB first), using NOMA_QAM_MOD.

k = round(log2(M));
B = mod(floor((0:M - 1) ./ 2.^(k - 1:-1:0).'), 2);   % k x M
X = noma_qam_mod(B(:), M);
end
