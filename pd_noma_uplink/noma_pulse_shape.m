function s = noma_pulse_shape(sym, g, sps)
%NOMA_PULSE_SHAPE  Upsample a symbol stream by sps and filter it with the RRC taps g.
%
%   s = NOMA_PULSE_SHAPE(sym, g, sps) returns a column of length
%   numel(sym)*sps + numel(g) - 1. Symbol j (0-based) is centred on sample
%   j*sps + (numel(g)-1)/2 + 1. With unit-energy g the waveform carries
%   E|sym|^2 per symbol, i.e. E|sym|^2/sps per sample.

u = zeros(numel(sym) * sps, 1);
u(1:sps:end) = sym(:);
s = conv(u, g(:));
end
