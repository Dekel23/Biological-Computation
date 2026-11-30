function params = noma_config()
%NOMA_CONFIG  Block 1 - Central configuration for the uplink PD-NOMA simulator.
%
%   params = NOMA_CONFIG() returns the default parameter struct. Every tunable
%   quantity of the simulator lives here; the processing blocks never
%   hard-code values. Edit the defaults below, or override fields in the
%   calling script before running, e.g.
%
%       params = noma_config();
%       params.mod.M    = [16 4];     % 16-QAM near user, QPSK far user
%       params.sic.zeta = 0.05;       % 5 % residual interference power
%       results = noma_run_simulation(params);
%
%   NOMA_RUN_SIMULATION validates the struct and computes the derived
%   quantities (params.derived) itself. If you call the blocks one by one,
%   run NOMA_VALIDATE_PARAMS first.
%
%   Per-user vectors: element 1 = User 1 (strong / near user),
%                     element 2 = User 2 (weak / far user).
%   A scalar in a per-user field is applied to every user. The number of
%   users K is numel(params.channel.h); the default is the 2-user system.

%% -------------------------------------------------------------- Frame
params.frame.numDataSymbols = 1e4;   % data symbols per user per frame (block)

%% ------------------------------------------------------ Pulse shaping
params.pulse.sps  = 8;      % samples per symbol (oversampling factor)
params.pulse.beta = 0.25;   % RRC roll-off factor, 0 <= beta <= 1
params.pulse.span = 10;     % RRC span in symbols (span*sps + 1 taps)

%% --------------------------------------------------------- Modulation
% Gray-mapped, unit-average-energy constellations:
%   2 = BPSK, 4 = QPSK, 16 = 16-QAM, 64 = 64-QAM, 256 = 256-QAM
params.mod.M = [4 4];       % [M1 M2]

%% --------------------------------------------------- Power allocation
% 'alpha' : P_k = alpha_k * Ptotal   (alpha_1 + alpha_2 = 1, alpha_1 > alpha_2)
% 'direct': P_k = params.power.P(k)  (individual transmit powers, linear)
params.power.mode   = 'alpha';
params.power.alpha  = [0.8 0.2];    % [alpha_1 alpha_2]
params.power.Ptotal = 1;            % total transmit power budget (linear)
params.power.P      = [0.8 0.2];    % [P1 P2], used only in 'direct' mode

%% ------------------------------------------------------------ Channel
% Nominal complex gains [h1 h2]. Per-user model:
%   'fixed'    : h_k is used as given (deterministic AWGN / static flat channel)
%   'rayleigh' : h_k ~ |h_k| * CN(0,1)
%   'rician'   : h_k  = |h_k| * ( sqrt(K/(K+1)) e^{j angle(h_k)} + sqrt(1/(K+1)) CN(0,1) )
% So |h_k|^2 is always the mean power gain (large-scale path loss).
% Block fading: a new realisation is drawn every frame.
params.channel.h          = [1, 0.7*exp(1j*pi/6)];
params.channel.model      = {'fixed', 'fixed'};
params.channel.ricianK_dB = [6 6];  % Rician K-factor [dB], 'rician' only

%% ------------------------------------- Synchronisation offsets (toggle)
% Integer timing offsets at the oversampled rate (3 samples = 3/8 symbol at
% sps = 8) and carrier-phase offsets. The receiver has ideal timing for
% each user; the phase offset is absorbed into the channel estimate.
params.offsets.enable        = false;
params.offsets.delay_samples = [0 3];    % per user [samples]
params.offsets.phase_deg     = [0 40];   % per user [deg]

%% ------------------------------------------------- Channel estimation
% 'perfect' : genie CSI (h_est = true composite gain)
% 'pilot'   : least-squares estimate from time-multiplexed Zadoff-Chu pilots
% 'given'   : use params.chEst.h_given as [h1_est h2_est] (e.g. to test CSI mismatch)
params.chEst.method       = 'pilot';
params.chEst.numPilots    = 32;      % pilot symbols per user per frame
params.chEst.guardSymbols = 8;       % zero symbols after each pilot burst
params.chEst.h_given      = params.channel.h;

%% ------------------------------------------------------- SIC receiver
% zeta: imperfect-SIC factor in [0,1] = fraction of the cancelled user's
% received POWER left after cancellation (residual = sqrt(zeta)*h_k*s_k).
% 0 = ideal SIC, 1 = no cancellation at all.
params.sic.zeta  = 0;
params.sic.order = 'auto';  % 'auto' = strongest estimated |h_k|^2 P_k first, or a permutation, e.g. [1 2]

%% ------------------------------------------------- Noise / SNR sweep
% sweepType : 'EbN0' -> Eb/N0, Eb = Es / sum_k log2(M_k) (energy per aggregate data bit)
%             'SNR'  -> Es/N0 per composite symbol
% reference : 'rx' -> Es = sum_k E|h_k|^2 P_k (average received superimposed power)
%             'tx' -> Es = sum_k P_k (total transmit power; path loss then lowers each user's SNR)
% calibration: 'analytic' (from the expected power) or 'measured' (from the
%             frame's actual signal, like awgn(...,'measured'); avoid with fading)
params.noise.sweepType   = 'EbN0';
params.noise.sweep_dB    = 0:2:26;
params.noise.reference   = 'rx';
params.noise.calibration = 'analytic';

%% ------------------------------------------------ Monte-Carlo control
% Each sweep point runs until every user has minErrors bit errors or maxBits
% bits (and at least minFrames frames). With fading, use minFrames >= 200
% and a shorter frame so that the BER averages over channel realisations.
params.sim.seed             = 2026;
params.sim.minErrors        = 200;
params.sim.maxBits          = 2e6;   % per user, per sweep point
params.sim.minFrames        = 1;
params.sim.maxFrames        = 1e4;
params.sim.stopAtZeroErrors = true;  % skip remaining points once no user has errors
params.sim.verbose          = true;

%% ------------------------------------------------------------- Output
params.plot.enable      = true;
params.plot.snapshot_dB = 20;   % operating point of the constellation / waveform snapshot
params.plot.maxPoints   = 3000; % max points drawn per constellation
params.plot.saveDir     = '';   % non-empty: save figures as PNG to this folder
end
