# Uplink Power-Domain NOMA (PD-NOMA) link simulator — MATLAB

A modular, fully parameterised link-level simulation of a **2-user uplink PD-NOMA**
system. Two users transmit at the same time and frequency to one shared receiver,
separated only by received power, and the receiver uses a **successive interference
cancellation (SIC)** detector. Every tunable quantity lives in one `params` struct
(`noma_config.m`), and each signal-processing block is its own function file.

```
 User 1 bits ─► Gray map ─► frame ─► RRC ─► √P1 ─► s1(t) ─► h1·e^{jφ1}, τ1 ─┐
                                                                          (+)─► + n(t) ─► r(t)
 User 2 bits ─► Gray map ─► frame ─► RRC ─► √P2 ─► s2(t) ─► h2·e^{jφ2}, τ2 ─┘
                 └──────────── tx_modem ───────────┘        └──── channel_model ────┘

 r(t) ─► matched RRC ─► sample @ τk ─► LS channel est. ─► SIC: detect strongest ─► re-modulate,
         └──────────── rx_modem_frontend ────────────┘        subtract (1-√ζ)·ĥ1·ŝ1(t) ─► detect next
                                                              └────────── sic_detector ──────────┘
```

## Quick start

```matlab
cd pd_noma_uplink
main_pd_noma            % default run: QPSK/QPSK, alpha = [0.8 0.2], Eb/N0 sweep, 3 figures
noma_selftest           % 13 self-checks (about 20 s)
study_imperfect_sic     % BER vs Eb/N0 for several zeta values
study_power_allocation  % BER of both users vs alpha_1 at fixed transmit SNR
```

Change any parameter without touching the processing code:

```matlab
params = noma_config();
params.mod.M          = [16 4];        % 16-QAM near user, QPSK far user
params.power.alpha    = [0.95 0.05];
params.sic.zeta       = 0.01;          % 1 % residual interference power
params.offsets.enable = true;          % asynchronous users (timing + phase offsets)
results = noma_run_simulation(params); % validates params, runs the sweep
noma_plot_results(results);
```

Toolboxes: none required. `rcosdesign` (Signal Processing Toolbox) is used when it
is available; otherwise an identical closed-form RRC is used. The Gray mapper and
demapper are self-contained so the bit mapping is exactly known (and matches the
analytical BER). The code also runs in GNU Octave (verified with Octave 8.4).

## File map

| Block | File | Role |
|---|---|---|
| 1 | `noma_config.m` | **All parameters** with defaults and documentation |
| 1b | `noma_validate_params.m` | Checks, scalar→per-user broadcasting, derived quantities (RRC taps, pilots, frame layout, noise reference, nominal SIC order) |
| 2 | `tx_modem.m` | Independent bit sources, Gray mapping, TDM pilots, RRC shaping, √P_k scaling. Returns `s1(t)`, `s2(t)` separately (`tx.s(:,k)`) |
| 3 | `channel_model.m` | Per-user `h_k` (fixed / Rayleigh / Rician block fading), optional timing and phase offsets, superposition `h1·s1 + h2·s2`, calibrated complex AWGN |
| 4 | `rx_modem_frontend.m` | Matched RRC filter, group-delay-compensated symbol-rate sampling per user, channel estimation (`perfect` / `pilot` LS / `given`) |
| 5 | `sic_detector.m` | Power-ordered SIC with waveform-level reconstruction and cancellation, imperfect-SIC factor ζ, real error propagation |
| 6 | `noma_run_simulation.m` | Monte-Carlo engine: error-count / bit-budget stopping, BER, SER, channel-estimation NMSE, decoding-order statistics |
| 6b | `noma_theory_ber.m` | Exact analytical BER (first decoded user) and genie-aided SIC bound (later users) |
| 7 | `noma_plot_results.m` | BER curves, waveform and constellation snapshot, channel-estimation NMSE |
| — | `noma_qam_mod.m`, `noma_qam_demod.m`, `noma_qam_constellation.m` | Gray BPSK / square M-QAM, unit average energy |
| — | `noma_pulse_shape.m`, `noma_apply_delay.m`, `noma_build_frame.m`, `noma_noise_variance.m` | Shared helpers (used by both transmitter and SIC re-modulator) |
| — | `main_pd_noma.m`, `study_*.m`, `noma_selftest.m` | Entry point, parameter studies, verification |

## Signal model and conventions

**Transmit.** User *k* maps bits to unit-energy symbols `a_k[n]` (Gray), and the
upsampled frame is filtered with a unit-energy RRC `g(t)` (roll-off `beta`, `span`
symbols, `sps` samples per symbol) and scaled by `√P_k`:

    s_k(t) = √P_k · Σ_n a_k[n] g(t − nT)

Power allocation: `'alpha'` mode `P_k = alpha_k · Ptotal` (with `alpha_1 + alpha_2 = 1`;
renormalised with a warning if needed, and a warning if `alpha_1 ≤ alpha_2`), or
`'direct'` mode with `params.power.P = [P1 P2]`.

**Channel.** `r(t) = Σ_k h_k e^{jφ_k} s_k(t − τ_k) + n(t)`, `n ~ CN(0, N0)`.

* `params.channel.h` holds the nominal complex gains. For `'rayleigh'` / `'rician'`,
  `|h_k|²` is the mean power gain (path loss) and `angle(h_k)` the LOS phase. The channel is
  block fading: constant over one frame, independent between frames.
* Offsets (`params.offsets.enable`): integer timing offsets `τ_k` at the
  oversampled rate (sub-symbol resolution, e.g. 3/8 T) and carrier-phase offsets
  `φ_k`. Users with different `τ_k` interfere through the full RC pulse shape
  (asynchronous NOMA).

**Noise calibration** (`noma_noise_variance.m`). With unit-energy RRC taps, a per-sample
noise variance `N0` is also the noise variance at the matched-filter output, so
per-symbol `Es/N0` is exact:

| `noise.reference` | `Es` (per composite symbol) |
|---|---|
| `'rx'` (default) | `Σ_k E|h_k|² P_k`: average received superimposed power |
| `'tx'` | `Σ_k P_k`: total transmit power (path loss then lowers each user's SNR; use it for power-allocation studies at a fixed noise floor) |

`sweepType = 'EbN0'` uses `Eb = Es / Σ_k log2(M_k)`, the energy per *aggregate*
data bit (pilots not counted). `'SNR'` sweeps `Es/N0` directly. `calibration = 'measured'`
measures the frame's actual signal power instead (like `awgn(...,'measured')`);
keep `'analytic'` for fading, otherwise the fading is normalised away.
`sweep_dB = Inf` gives a noiseless channel.

**Frame and pilots.** Each user sends an `Np`-symbol Zadoff-Chu pilot in its own
time slot while the others are silent (orthogonal, TDM), followed by `Ng` guard
symbols that absorb pulse tails and timing offsets:

    user 1: [ p1 | 0…0 |  0  | 0…0 | data1 ]
    user 2: [ 0  | 0…0 | p2  | 0…0 | data2 ]

The LS estimate is `ĥ_k = p_kᴴ z_p / (√P_k ‖p_k‖²)`. Its NMSE bound
`N0 / (Np P_k |h_k|²)` is plotted against the simulation. Symbol timing is genie-aided
(perfect synchronisation). The phase offset is absorbed into `ĥ_k`.

**SIC receiver.** With `sic.order = 'auto'` users are decoded in descending
*estimated* received power `|ĥ_k|² P_k` (re-evaluated every frame, which matters
under fading). Stage *s*:

1. sample the matched-filtered **residual waveform** at user *k*'s timing,
2. equalise: `zEq = z / (ĥ_k √P_k)`,
3. hard Gray decision → bits and `x̂_k`,
4. re-modulate the whole frame (known pilots + `x̂_k`), apply `ĥ_k`, `√P_k` and `τ_k`,
   and subtract `(1 − √ζ)` times it from the residual.

Cancelling the waveform (not the symbol samples) keeps SIC correct with
asynchronous users. Wrong decisions are subtracted as they are, so **error propagation
is simulated, not assumed away**.

**Imperfect SIC, ζ.** `params.sic.zeta` is the fraction of the cancelled user's
received **power** that remains: residual = `√ζ · ĥ_k s_k(t)`. ζ = 0 is ideal SIC,
ζ = 1 is no cancellation (pure single-user detection), the conventional
"residual interference ζ|h|²P" model of the NOMA literature.

## Analytical reference (`noma_theory_ber.m`)

For fixed channels and symbol-synchronous users, the user decoded at stage *s* sees
`zEq = x_k + Σ_j c_j x_j + w`, with discrete interference coefficients `c_j`
(full amplitude for users not yet decoded, `√ζ` times it for users already
cancelled). The BER is computed **exactly** by enumerating all interferer symbol
combinations and integrating the Gray-coded PAM decision regions of the I and Q
rails, using tail-stable Q-function evaluation. This is exact for the first
decoded user and a **genie-aided bound** (error-free earlier stages) for later
users. It applies to any mix of BPSK / square QAM and any ζ.

## Verification (`noma_selftest.m`)

All 13 checks pass (run in GNU Octave 8.4):

* mapper round trip, `E|x|² = 1` and Gray adjacency for M = 2…256
* RRC unit energy and residual ISI 6.7e-3 (span-10 truncation)
* matched-filter-output `Es/N0` = 10.00 dB for a 10 dB target; measured vs analytic N0 within 0.1 %
* zero bit errors for a noiseless run with asynchronous users and pilot CSI
* simulation vs theory within a 4σ binomial interval for QPSK/QPSK, 16-QAM/QPSK,
  BPSK/BPSK and for ζ = 0.02 (perfect CSI)
* Rayleigh block fading runs, and BER falls with SNR

## Example results

Default configuration (QPSK/QPSK, `alpha = [0.8 0.2]`, `h = [1, 0.7e^{jπ/6}]`, 32 LS pilots):

![BER](figures/ber_default.png)

The near user matches the exact theory. The far user sits about 0.2–0.3 dB above
its genie bound, the cost of LS channel estimation: the error in `ĥ1` leaves a
residual of strong-user power after SIC. With `chEst.method = 'perfect'` the simulation
falls on the bound, apart from a small error-propagation excess at low SNR.

![Snapshot](figures/snapshot_default.png)

Stage 1 sees 16 clusters: each User 1 point is split by User 2's superimposed QPSK.
Without SIC, User 2 is buried under the strong user. After SIC its QPSK is clean.

| Imperfect SIC | Power allocation (transmit SNR 20 dB) |
|---|---|
| ![zeta](figures/study_imperfect_sic.png) | ![alpha](figures/study_power_allocation.png) |

* Increasing ζ drives the second-decoded user into an error floor. Even ζ = 0.1 is
  enough to make User 2 unusable here, because the strong user is ~9 dB above it.
* The power split is a trade-off. For small `alpha_1`, User 2's simulated BER is far above its
  genie bound: it follows User 1's symbol-error rate, i.e. **SIC error propagation**
  dominates and sets the best operating point (≈ `alpha_1 = 0.75` here).
* Under Rayleigh / Rician fading with fixed power allocation, a BER floor appears
  in frames where fading collapses the received-power gap between the users. This is
  why practical uplink NOMA uses power control.

## Assumptions and extension points

* Uncoded transmission, hard decisions, one-tap (flat-fading) equalisation.
* Perfect symbol timing per user (`chan.delay` is known); no CFO.
* The code is written for K users (`numel(params.channel.h)`), so more users is a
  matter of extending the per-user vectors. Theory and plots support up to 8.
* Natural extensions: soft (LLR) demapping + channel coding, CFO and timing
  recovery, codeword-level SIC (CRC-gated cancellation), joint ML detection as an
  upper benchmark, and per-frame power control.
