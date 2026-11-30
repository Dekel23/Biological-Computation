function N0 = noma_noise_variance(params, sweep_dB, EsMeasured)
%NOMA_NOISE_VARIANCE  Map the sweep variable (Eb/N0 or SNR in dB) to the AWGN variance N0.
%
%   N0 = NOMA_NOISE_VARIANCE(params, sweep_dB) returns the complex noise
%   variance per sample, using the analytic reference energy
%   params.derived.EsRef. N0 = NOMA_NOISE_VARIANCE(params, sweep_dB, Es)
%   uses a measured energy per symbol Es instead.
%
%   Calibration (all derived from the unit-energy RRC):
%     * Noise of variance N0 per sample at the sps rate has variance N0 at
%       the matched-filter output, so N0 is the symbol-rate N0 and the
%       per-symbol SNR is Es/N0.
%     * Es = reference energy per composite (superimposed) symbol:
%         'rx': Es = sum_k E|h_k|^2 P_k     'tx': Es = sum_k P_k
%     * Eb = Es / sum_k log2(M_k), the energy per aggregate data bit
%       (pilots are not counted).
%   sweep_dB = Inf gives N0 = 0 (noiseless).

d = params.derived;
if nargin >= 3 && ~isempty(EsMeasured)
    Es = EsMeasured;
else
    Es = d.EsRef;
end
switch d.sweepType
    case 'EbN0', EsN0_dB = sweep_dB + 10 * log10(d.bitsPerCompositeSymbol);
    case 'SNR',  EsN0_dB = sweep_dB;
end
N0 = Es ./ 10.^(EsN0_dB / 10);
end
