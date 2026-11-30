function params = noma_validate_params(params)
%NOMA_VALIDATE_PARAMS  Block 1b - Check the configuration and pre-compute derived quantities.
%
%   params = NOMA_VALIDATE_PARAMS(params) checks every field of the struct
%   returned by NOMA_CONFIG, broadcasts scalar per-user fields, and fills
%   params.derived with everything the processing blocks need (RRC taps,
%   pilots, frame layout, powers, noise reference, ...). Any previous
%   params.derived is discarded, so it is safe to call again after editing.

if isfield(params, 'derived')
    params = rmfield(params, 'derived');
end
d = struct();

%% Users
h = params.channel.h(:).';
K = numel(h);
if K < 2
    error('noma:config', 'PD-NOMA needs at least 2 users; params.channel.h has %d element(s).', K);
end
if any(~isfinite(h)) || any(h == 0)
    error('noma:config', 'params.channel.h must contain finite, non-zero complex gains.');
end
params.channel.h = h;
d.K = K;

%% Modulation
M = local_expand(params.mod.M, K, 'params.mod.M');
for k = 1:K
    q = log2(M(k));
    isSquareQam = q >= 2 && abs(q - round(q)) < 1e-12 && mod(round(q), 2) == 0;
    if ~(M(k) == 2 || isSquareQam)
        error('noma:config', ['params.mod.M(%d) = %g is not supported. Use 2 (BPSK) ' ...
            'or a square QAM order (4, 16, 64, 256).'], k, M(k));
    end
end
d.M = M;
d.bitsPerSym = log2(M);
d.bitsPerCompositeSymbol = sum(d.bitsPerSym);
d.modNames = arrayfun(@local_mod_name, M, 'UniformOutput', false);

%% Frame size
local_check_int(params.frame.numDataSymbols, 1, 'params.frame.numDataSymbols');
Nd = params.frame.numDataSymbols;

%% Power allocation
d.powerMode = validatestring(params.power.mode, {'alpha', 'direct'});
switch d.powerMode
    case 'alpha'
        a = local_expand(params.power.alpha, K, 'params.power.alpha');
        if any(a <= 0)
            error('noma:config', 'params.power.alpha must be strictly positive.');
        end
        if abs(sum(a) - 1) > 1e-9
            warning('noma:alphaSum', 'params.power.alpha sums to %.4f; renormalising to 1.', sum(a));
            a = a / sum(a);
        end
        if any(diff(a) >= 0)
            warning('noma:alphaOrder', ['params.power.alpha is not strictly decreasing ' ...
                '(PD-NOMA convention: alpha_1 > alpha_2). Simulating anyway.']);
        end
        if ~(isscalar(params.power.Ptotal) && params.power.Ptotal > 0)
            error('noma:config', 'params.power.Ptotal must be a positive scalar.');
        end
        params.power.alpha = a;
        P = a * params.power.Ptotal;
    case 'direct'
        P = local_expand(params.power.P, K, 'params.power.P');
        if any(P <= 0)
            error('noma:config', 'params.power.P must be strictly positive.');
        end
end
d.P = P;

%% Pulse shaping
sps = params.pulse.sps;  span = params.pulse.span;  beta = params.pulse.beta;
local_check_int(sps, 2, 'params.pulse.sps');
local_check_int(span, 2, 'params.pulse.span');
if ~(isscalar(beta) && beta >= 0 && beta <= 1)
    error('noma:config', 'params.pulse.beta must be in [0, 1].');
end
if mod(span * sps, 2) ~= 0
    error('noma:config', 'params.pulse.span * params.pulse.sps must be even.');
end
[d.rrc, d.rrcSource] = local_rrc_taps(beta, span, sps);
d.L = numel(d.rrc);
d.groupDelay = (d.L - 1) / 2;          % per filter, in samples

%% Channel model
models = params.channel.model;
if ischar(models)
    models = repmat({models}, 1, K);
end
if ~iscell(models) || numel(models) ~= K
    error('noma:config', 'params.channel.model must be a string or a 1x%d cell array.', K);
end
for k = 1:K
    models{k} = validatestring(models{k}, {'fixed', 'rayleigh', 'rician'});
end
d.channelModels = models;
d.isFading = any(~strcmp(models, 'fixed'));
d.ricianK_dB = local_expand(params.channel.ricianK_dB, K, 'params.channel.ricianK_dB');

%% Synchronisation offsets
if params.offsets.enable
    d.delay = local_expand(params.offsets.delay_samples, K, 'params.offsets.delay_samples');
    if any(d.delay < 0) || any(d.delay ~= round(d.delay))
        error('noma:config', 'params.offsets.delay_samples must be non-negative integers.');
    end
    d.phase = local_expand(params.offsets.phase_deg, K, 'params.offsets.phase_deg') * pi / 180;
else
    d.delay = zeros(1, K);
    d.phase = zeros(1, K);
end

%% Channel estimation, pilots and frame layout
d.chEstMethod = validatestring(params.chEst.method, {'perfect', 'pilot', 'given'});
if strcmp(d.chEstMethod, 'pilot')
    Np = params.chEst.numPilots;
    Ng = params.chEst.guardSymbols;
    local_check_int(Np, 1, 'params.chEst.numPilots');
    local_check_int(Ng, 0, 'params.chEst.guardSymbols');
else
    Np = 0;  Ng = 0;              % no pilot overhead with genie / given CSI
end
if strcmp(d.chEstMethod, 'given')
    d.h_given = local_expand(params.chEst.h_given, K, 'params.chEst.h_given');
end
% Time-multiplexed (orthogonal) pilots: user k sends its Np-symbol
% Zadoff-Chu burst in slot k while the others are silent, followed by Ng
% guard symbols that absorb the pulse tails and timing offsets.
%   user k frame: [ 0 ... | p_k | 0 (guard) | 0 ... | data_k ]
slot = Np + Ng;
fr.Np = Np;
fr.Ng = Ng;
fr.pilotRegionLength = K * slot;
fr.pilotIdx = cell(1, K);
for k = 1:K
    fr.pilotIdx{k} = (k - 1) * slot + (1:Np).';
end
fr.Nd = Nd;
fr.dataIdx = fr.pilotRegionLength + (1:Nd).';
fr.Nf = fr.pilotRegionLength + Nd;
d.frame = fr;
d.pilots = complex(zeros(Np, K));
if Np > 0
    zcRoots = local_zc_roots(Np, K);
    for k = 1:K
        d.pilots(:, k) = local_zadoff_chu(Np, zcRoots(k));
    end
end

%% Waveform bookkeeping
d.Ns = fr.Nf * sps + d.L - 1;                    % transmit waveform length
d.Nr = d.Ns + max(d.delay);                       % received waveform length
d.dataSampleIdx = d.groupDelay + (fr.dataIdx(1) - 1) * sps + (1:Nd * sps).';

%% SIC receiver
zeta = params.sic.zeta;
if ~(isscalar(zeta) && zeta >= 0 && zeta <= 1)
    error('noma:config', 'params.sic.zeta must be a scalar in [0, 1].');
end
if ischar(params.sic.order)
    d.sicOrderMode = validatestring(params.sic.order, {'auto'});
    [~, d.decodeOrder] = sort(abs(h).^2 .* P, 'descend');   % nominal (perfect-CSI) order
else
    ord = params.sic.order(:).';
    if ~isequal(sort(ord), 1:K)
        error('noma:config', 'params.sic.order must be ''auto'' or a permutation of 1:%d.', K);
    end
    d.sicOrderMode = 'fixed';
    d.decodeOrder = ord;
end

%% Noise
d.sweepType        = validatestring(params.noise.sweepType, {'EbN0', 'SNR'});
d.noiseReference   = validatestring(params.noise.reference, {'rx', 'tx'});
d.noiseCalibration = validatestring(params.noise.calibration, {'analytic', 'measured'});
sw = params.noise.sweep_dB;
if ~isnumeric(sw) || isempty(sw) || any(isnan(sw(:)))
    error('noma:config', 'params.noise.sweep_dB must be a non-empty numeric vector.');
end
params.noise.sweep_dB = sw(:).';
switch d.noiseReference
    case 'rx', d.EsRef = sum(abs(h).^2 .* P);   % average received composite energy / symbol
    case 'tx', d.EsRef = sum(P);                % total transmit energy / symbol
end
if strcmp(d.noiseCalibration, 'measured') && d.isFading
    warning('noma:measuredFading', ['noise.calibration = ''measured'' normalises the noise ' ...
        'to each frame''s instantaneous power, which removes the fading from the BER. ' ...
        'Use ''analytic'' with fading channels.']);
end

%% Monte-Carlo control
local_check_int(params.sim.minErrors, 1, 'params.sim.minErrors');
local_check_int(params.sim.minFrames, 1, 'params.sim.minFrames');
if ~(params.sim.maxBits >= 1),  error('noma:config', 'params.sim.maxBits must be >= 1.'); end
if ~(params.sim.maxFrames >= params.sim.minFrames)
    error('noma:config', 'params.sim.maxFrames must be >= params.sim.minFrames.');
end
if d.isFading && params.sim.minFrames < 100
    warning('noma:fewFrames', ['Fading channel with params.sim.minFrames = %d: the BER is ' ...
        'averaged over few channel realisations. Consider minFrames >= 200 and ' ...
        'a shorter frame (params.frame.numDataSymbols).'], params.sim.minFrames);
end

%% Output defaults (tolerate hand-built structs)
if ~isfield(params, 'plot'),              params.plot = struct(); end
if ~isfield(params.plot, 'enable'),       params.plot.enable = true; end
if ~isfield(params.plot, 'snapshot_dB'),  params.plot.snapshot_dB = max(params.noise.sweep_dB(isfinite(params.noise.sweep_dB))); end
if ~isfield(params.plot, 'maxPoints'),    params.plot.maxPoints = 3000; end
if ~isfield(params.plot, 'saveDir'),      params.plot.saveDir = ''; end

d.validated = true;
params.derived = d;
end

% ======================================================================
function v = local_expand(v, K, name)
% Broadcast a scalar to 1xK, or check that a vector has K elements.
v = v(:).';
if isscalar(v)
    v = repmat(v, 1, K);
end
if numel(v) ~= K
    error('noma:config', '%s must have 1 or %d elements (got %d).', name, K, numel(v));
end
end

function local_check_int(x, lo, name)
if ~(isscalar(x) && isfinite(x) && x == round(x) && x >= lo)
    error('noma:config', '%s must be an integer >= %d.', name, lo);
end
end

function s = local_mod_name(M)
switch M
    case 2,    s = 'BPSK';
    case 4,    s = 'QPSK';
    otherwise, s = sprintf('%d-QAM', M);
end
end

function [g, src] = local_rrc_taps(beta, span, sps)
% Unit-energy root-raised-cosine taps (span*sps + 1, symmetric, real).
% Uses rcosdesign (Signal Processing Toolbox) when available, otherwise
% the closed-form RRC impulse response (identical up to rounding).
try
    g = rcosdesign(beta, span, sps, 'sqrt');
    src = 'rcosdesign';
catch
    t = (-span * sps / 2 : span * sps / 2) / sps;     % time in symbol periods
    g = (sin(pi * t * (1 - beta)) + 4 * beta * t .* cos(pi * t * (1 + beta))) ...
        ./ (pi * t .* (1 - (4 * beta * t).^2));
    g(abs(t) < 1e-12) = 1 - beta + 4 * beta / pi;
    if beta > 0
        sing = abs(abs(4 * beta * t) - 1) < 1e-10;
        g(sing) = beta / sqrt(2) * ((1 + 2 / pi) * sin(pi / (4 * beta)) ...
                                  + (1 - 2 / pi) * cos(pi / (4 * beta)));
    end
    src = 'closed-form RRC (rcosdesign not available)';
end
g = g(:).' / norm(g);
end

function r = local_zc_roots(N, K)
% First K roots in 1..N-1 that are co-prime with N (cycled if too few).
cand = find(gcd(1:max(N - 1, 1), N) == 1);
if isempty(cand), cand = 1; end
r = cand(mod(0:K - 1, numel(cand)) + 1);
end

function p = local_zadoff_chu(N, u)
% Unit-modulus Zadoff-Chu sequence of length N and root u.
n = (0:N - 1).';
if mod(N, 2) == 0
    p = exp(-1j * pi * u * n.^2 / N);
else
    p = exp(-1j * pi * u * n .* (n + 1) / N);
end
end
