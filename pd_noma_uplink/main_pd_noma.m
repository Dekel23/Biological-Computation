%% MAIN_PD_NOMA  2-user uplink Power-Domain NOMA link simulation (entry point)
%
%   Two users transmit at the same time and frequency to a shared receiver,
%   separated only by received power. The receiver uses successive
%   interference cancellation (SIC).
%
%   Processing chain (one file per block):
%     Block 1  noma_config / noma_validate_params   configuration
%     Block 2  tx_modem                             bits -> Gray map -> RRC -> sqrt(P_k)
%     Block 3  channel_model                        h_k, offsets, superposition, AWGN
%     Block 4  rx_modem_frontend                    matched filter, sampling, channel estimates
%     Block 5  sic_detector                         ordered detection + waveform cancellation
%     Block 6  noma_run_simulation / noma_theory_ber Monte-Carlo BER/SER + analytical reference
%     Block 7  noma_plot_results                    figures
%
%   Edit noma_config.m for the defaults, or override fields below.

clear; close all;

params = noma_config();

% ---- Example overrides (uncomment to try) ------------------------------
% params.mod.M            = [16 4];                    % 16-QAM near user, QPSK far user
% params.power.alpha      = [0.9 0.1];
% params.sic.zeta         = 0.05;                      % imperfect SIC
% params.offsets.enable   = true;                      % asynchronous users
% params.chEst.method     = 'perfect';                 % genie CSI
% params.channel.model    = {'rayleigh', 'rayleigh'};  % block Rayleigh fading
% params.frame.numDataSymbols = 500;                   %   (shorter blocks ...
% params.sim.minFrames    = 500;                       %    ... averaged over many frames)
% params.noise.sweep_dB   = 0:3:45;
% params.plot.saveDir     = 'figures';

results = noma_run_simulation(params);

if results.params.plot.enable
    noma_plot_results(results);
end
