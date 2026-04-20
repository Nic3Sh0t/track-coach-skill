# pipeline_parameters.md

## Purpose

This file is loaded by the sows-coach skill in two phases:
1. **Pre-pipeline:** when choosing flags or deciding whether to bypass the default wrapper.
2. **Post-pipeline (during Tier 2 detection):** when reading the pipeline's outputs and detecting
   conditions that require flagging in §6 of `claude_session_notes.md`.

This file covers parameter mechanics, wrapper defaults, bypass cases, and Tier 2 signals + response
templates. It does NOT cover driving interpretation, classification, or per-corner reference data —
those live in `interpretation_playbook.md` and `sows_ccw_guide.md` respectively.

---

## 1. Default flag set rationale

The wrapper `scripts/run_sows_analysis.sh` invokes the pipeline with this flag set:

```bash
python -m trackcoach.pipeline \
  --csv <processed.csv> \
  --outdir <outdir> \
  --preset sows_track \
  --apex-auto-tune \
  --apex-target-min 12 \
  --apex-target-max 16 \
  --analyze-issues \
  --topk 8 \
  --plot false
```

### 1.1 `--preset sows_track`

**What it does:** Applies a named parameter preset defined in `trackcoach/config.py`. The preset
sets attributes on the args namespace before any other processing.

**Honest characterization:** mostly decorative, marginally functional.

The only numeric delta `sows_track` applies vs. the `default` preset is changing
`apex_height_quantile` from 0.78 to 0.75. Every other preset value (brake thresholds, event
detection thresholds, segment window, stability weight, topk) is identical to the default preset.

Furthermore, since `--apex-auto-tune` Stage 1 scans `q ∈ {0.75, 0.78, 0.80}` regardless of the
starting value, the preset's `q` of 0.75 may not change the chosen outcome in many sessions —
auto-tune's search covers both the preset and default values.

**Why keep it then:**
- Documents intent: anyone reading the wrapper sees immediately this is SOWS-scoped
- Correctly seeds `base_q` of 0.75 passed to `auto_tune_apex_params`, which matters in edge cases
  where auto-tune exhausts all stages without finding a target-range match (the base value is the
  fallback per [pipeline.py:646](trackcoach/pipeline.py#L646))

**When to deviate:** essentially never within MVP scope. If the data is non-SOWS, the skill should
refuse rather than swap presets.

### 1.2 `--apex-auto-tune` + `--apex-target-min 12 --apex-target-max 16`

**What it does:** Auto-tunes apex detection parameters by searching multiple stages (q, min_gap_m,
prom_mult, post_merge_gap_m) until the detected turn count falls within `[target-min, target-max]`.
Stops at the first hit. Saves the chosen params to `<outdir>/apex_params.json`.

**Why default for SOWS:** SOWS CCW (post-2025 remap) has ~13 major turns in the Speed Ventures
configuration (T1 outside + T5 Chicane). Target range `[12, 16]` provides headroom for layout
variants and noise tolerance. Auto-tune is more robust than manually pinning q/min_gap_m for new
data with unknown sampling characteristics.

**Boundary awareness:** even within the target range, results at the boundary (turn count == 12
or 16) or one-off the boundary (turn count == 13 or 15) are surfaced in §6 of the notes per §5.2
below. Auto-tune at the boundary may have made a borderline choice; one-off the boundary is most
likely the natural turn-resolution for the data and is logged for awareness rather than as an
alarm.

**When to deviate:**
- User explicitly wants a grid scan instead → use `--apex-scan` (see §2.4)
- User has manually pinned values they know work for their data → drop `--apex-auto-tune` and
  pass `--apex-height-quantile X --min-turn-gap-m Y` explicitly
- Data has dramatically different turn density (not SOWS) → skill should refuse, not retune

### 1.3 `--analyze-issues --topk 8`

**What it does:** Runs the issue analysis module (per [analysis.py](trackcoach/analysis.py)) and
emits `top_issues.csv` ranking the worst corners by composite score (performance deviation +
stability score). `--topk 8` limits the report to the worst 8 corners.

**Why default:** the skill's interpretation layer (per `interpretation_playbook.md`) requires
`top_issues.csv` to exist. Without `--analyze-issues`, this file is not produced.

**When to deviate:** rarely. User can request larger `--topk` if they want a longer issue list
(e.g., `--topk 13` to see every detected corner ranked).

### 1.4 `--plot false`

**What it does:** suppresses generation of PNG visualization files (trajectory plots, curvature
plots, braking-point overlays, consistency heatmaps).

**Why default:** the skill writes a text-based notes file; PNGs aren't consumed by the
interpretation step. Generating them adds ~30s per run with no MVP value.

**When to deviate:** user explicitly asks for plots (e.g., "I want to see the braking point
overlay") → set `--plot true` for that run.

### 1.5 No `--generate-advice`

**What it does (when used):** invokes the LlamaCloud-based coaching report generator in
[advice.py](trackcoach/advice.py), producing `coaching_advice_report.md` via an external LLM API.

**Why omitted:** the sows-coach skill IS the coaching layer — it interprets CSVs directly and
writes `claude_session_notes.md` using domain knowledge encoded in `references/`. Calling another
LLM through the pipeline would be redundant, add API key dependency, and introduce a second
authoritative-looking artifact alongside the skill's notes (per design decision #1).

**When to deviate:** if the user explicitly wants the LlamaCloud advice as a separate artifact
alongside the skill's notes (e.g., for comparison evaluation), pass `--generate-advice` AND ensure
the user has `Llama/llamacloud_config.json` configured.

---

## 2. When to bypass the wrapper

Cases where the skill should invoke `python -m trackcoach.pipeline ...` directly with custom flags
instead of calling `scripts/run_sows_analysis.sh`. The wrapper handles strip + preprocess + standard
flags; bypass means doing all three steps manually.

Subsections ordered roughly by expected frequency in this user's workflow (most common first).

### 2.1 User wants column overrides (--lat-col, --speed-col, --time-col, --lap-col, --along-col)

Tier 1 validation messages (SKILL.md Step 2) prompt the user with the override syntax when columns
are missing or ambiguous. When the user provides an override, pass it through to the pipeline
directly — don't try to encode it in the wrapper. This is the most common bypass case because
column-name surprises are the most common Tier 1 failure mode.

### 2.2 Duplicate `speed` column from RaceChrono v3 exports

RaceChrono Pro v10.x exports include a `speed` column TWICE in the data header — one GPS-sourced
(line 12 source annotation: `100: gps`), one OBD-derived (line 12 annotation: `200: obd`). After
the strip + preprocess steps, these become `speed` and `speed.1` (or similar) in the cleaned CSV.

`io_utils.find_column_by_aliases` picks one non-deterministically based on column iteration order.
GPS-sourced speed is the better default (independent of OBD connection quality), but auto-detection
may pick OBD-derived.

**Verification (Stage 3 task, not pre-emptive):** after the first pipeline run on a 2026-04-04
session, check the pipeline log for which column it picked as the speed column. If it picked the
OBD-derived one (typically the second `speed` column), pin via:

```bash
python -m trackcoach.pipeline --csv ... --speed-col "speed" ...
```

(Or whatever exact name pandas assigns to the GPS-sourced column after deduplication.) Bypass the
wrapper for this one run while pinning, then update the wrapper if the pinning needs to be
permanent.

### 2.3 User requests `--plot true` (visualizations)

To generate visualization PNGs (trajectory, curvature, braking points, consistency heatmaps), call
the pipeline manually with `--plot true`. Wrapper omits plots by default (§1.4). All other flags
should match the wrapper's defaults so the rest of the analysis is consistent.

### 2.4 User requests `--apex-scan` (grid scan instead of auto-tune)

`--apex-scan` runs all 81 parameter combinations (3×3×3×3 grid) and emits `apex_scan.csv` ranked by
how close each combo gets to the target range. Useful for diagnosing why auto-tune converged
unexpectedly, or for one-off parameter exploration.

If user requests this, replace `--apex-auto-tune` with `--apex-scan` in a manual pipeline call.
Don't run both in the same invocation.

### 2.5 User requests different `--topk`

Pass through directly. No bypass needed if the user just wants more issues — could in principle be
exposed as a wrapper argument, but for MVP just call the pipeline manually with `--topk N`.

### 2.6 User explicitly analyzes a historical PS4S session

If the user asks the skill to run on a historical PS4S session (e.g., one of the 2025 archives),
the wrapper executes normally — strip, preprocess, pipeline all work the same. No bypass needed
for the run itself. **Drift comparison will auto-skip** because no same-compound sibling exists in
the sessions/ history (per decisions #31 and #41); §3 of the notes will surface this explicitly:

> *"No prior session with matching tire compound found for drift comparison. Prior sessions on
> [list of compounds seen] treated as historical archive."*

This is by-design behavior, not a wrapper issue. For comparing two PS4S sessions to each other,
the user would need to invoke the wrapper on each and diff resulting notes manually —
cross-compound drift comparison is out of MVP scope.

### 2.7 Unusual sampling rate (< 5 Hz)

Pipeline's smoothing window is time-indexed (`--smooth-win-sec 0.5`), so it auto-adapts to
sampling rate. But at very low rates (< 5 Hz), 0.5 s = 2-3 samples, which is too few for the
SavGol filter's polynomial order 2 fit.

If this happens (rare for this user — historical data has been 20-60 Hz), pass
`--smooth-win-sec 1.0` or higher to ensure the window has enough samples. Note: high-frequency
dynamics (sharp brake transients) become un-resolvable at low rates; flag in §6 of notes.

---

## 3. Apex parameter selection

The four core apex detection parameters in `trackcoach.detect.detect_apexes_by_curvature`:

### 3.1 `--apex-height-quantile` (q), default 0.78 (sows_track preset: 0.75)

**Effect:** curvature peaks below the qth quantile of all curvature values are filtered out.
- Increase q (0.80-0.85) → stricter, fewer peaks accepted as apexes
- Decrease q (0.70-0.75) → more permissive, more peaks accepted

**Tuning intuition for SOWS:** the auto-tune Stage 1 scan covers q ∈ {0.75, 0.78, 0.80}. The
correct value depends on session-specific noise: smoother data tolerates lower q; noisier data
needs higher q to filter chaff.

### 3.2 `--min-turn-gap-m`, default 65.0 m

**Effect:** minimum arc-length distance between adjacent apex peaks. Peaks closer than this are
filtered (only the higher-curvature one survives).

**Tuning intuition:** depends on track turn density. SOWS averages ~250-300 m between successive
turn apexes; 65 m is well below that, allowing dense regions like T5 Chicane (if present) to be
resolved as separate apexes. For tracks with very tight chicanes, may need to lower; for high-speed
tracks with widely spaced corners, can raise to 75-85 m to suppress spurious mid-corner peaks.

### 3.3 `--apex-prom-mult`, default 0.60

**Effect:** prominence threshold for peak detection. `prominence = IQR(κ) × prom_mult`. Peaks whose
prominence (height above neighboring valleys) is below this are filtered.

**Tuning intuition:** rarely tuned manually. Higher values (0.7-0.8) suppress shallow peaks (more
selective); lower values (0.4-0.5) include borderline peaks. Auto-tune Stage 3 sweeps this.

### 3.4 `--post-merge-gap-m`, default 45.0 m

**Effect:** after initial peak detection, peaks closer than this distance are merged (the
higher-curvature one wins).

**Tuning intuition:** rarely tuned manually. Acts as a cleanup pass for noise-driven near-duplicates.
Auto-tune Stage 3 sweeps this jointly with `prom_mult`.

### 3.5 When auto-tune is enough vs. manual pinning

**Auto-tune is enough when:**
- Turn count converges within `[12, 16]` (target range)
- The chosen `q` is in the middle of Stage 1's scan set (`{0.75, 0.78, 0.80}` → middle = 0.78)
- The data is similar enough to prior sessions that `apex_params.json` doesn't drift dramatically

**Manual pinning is warranted when:**
- Auto-tune lands at the boundary of the target range (turn count == 12 or 16) → see §5.2 for
  Tier 2 response (at-edge variant)
- Auto-tune exhausts all stages without converging → see §5.1 for Tier 2 response
- The user has a known-good `apex_params.json` from a previous session and wants to lock it for
  diff comparison purposes

### 3.6 How to read `apex_params.json`

The JSON contains exactly four fields: `q`, `min_gap_m`, `prom_mult`, `post_merge_gap_m`.

**Verified complete** from `pipeline.py` (auto-tune branch lines 645-666) and
`detect.py:auto_tune_apex_params` (lines 598-689); no `stage_hit`, `converged` flag, or
echoed-back target range exists. The only way to detect whether auto-tune converged within target
vs. fell back to defaults is by comparing the turn count in `corner_cards.csv` against
`[target_min, target_max]` — this is what §5.1 / §5.2 use for detection.

**Drift across sessions:**

| Drift signal | Likely cause |
|---|---|
| q rises by >0.03 | Data noisier than prior session (lower SNR) — auto-tune needed stricter peak threshold |
| q falls by >0.03 | Data smoother than prior session (better SNR) — auto-tune was permissive |
| min_gap_m changes by >10 m | Apex spatial distribution shifted — possible track layout misread or low-data corner missed |
| prom_mult / post_merge_gap_m changed | Stage 3 was reached — Stages 1 and 2 didn't converge |

If the user reported a tire/condition change in Q2 (per skill workflow Step 3), drift attribution
is constrained: tire/grip changes can shift cornering line which shifts apex spatial distribution,
potentially explaining `min_gap_m` drift. Stage-3 reach (last row above) without a Q2 change likely
points to data quality (sampling rate, GPS noise) rather than driving change.

---

## 4. Brake parameter selection

### 4.1 `--brake-thr-g`, default −0.28; `--brake-onset-thr-g`, default −0.15

**`--brake-thr-g`:** threshold for "heavy_brake" event detection. Longitudinal G ≤ −0.28 triggers
the event.

**`--brake-onset-thr-g`:** threshold for brake-onset detection. The first sample with longitudinal
G ≤ −0.15 marks `s_brake_onset` per corner.

**Tuning intuition:**
- Low-grip days (rain, cold tires) → reduce magnitudes (`--brake-thr-g -0.22`,
  `--brake-onset-thr-g -0.10`) so events are still detected at lower decelerations
- High-grip days (fresh slicks, hot conditions) → raise magnitudes (`--brake-thr-g -0.35`) to
  filter out non-event braking
- For this user (RE71RS on a typical SOWS day): defaults are calibrated. Don't tune unless data
  shows obvious miscalibration (e.g., heavy_brake events on every corner = threshold too low; no
  heavy_brake events at all = threshold too high)

### 4.2 Sampling rate variance and brake event precision

**Sampling rate context (PERMANENT for this user — NOT a Tier 2 condition):**

Sampling rate varies session-to-session in this user's RaceChrono data (20-60 Hz observed across
2026-04-04 sessions: AM and Midday at ~58.8 Hz, PM at 20 Hz; the user's stated baseline
expectation is ~20 Hz, but actual data shows variance).

Pipeline handles this transparently:
- `--smooth-win-sec 0.5` is time-indexed: SavGol filter window auto-computes from sampling
  interval, preserving ~0.5 s temporal extent regardless of sample density
- Apex detection is arc-length-indexed: κ(s) computation operates in spatial domain, sample
  density only affects spatial resolution (still well below corner-feature scales at 20 Hz)

This is NOT a Tier 2 condition — do not flag in §6 of notes for general sampling-rate variance.

**Brake event timing precision caveat (CONDITIONAL — flag when sampling < 30 Hz):**

At 20 Hz, brake-onset timing has ±25 ms inherent resolution, which translates to:
- ~1.8 m distance uncertainty at 60 m/s (high-speed brake zone)
- ~0.9 m distance uncertainty at 30 m/s (slow-corner brake zone)

Against the wrapper's defaults `--late-brake-thr-m 7.0` and `--early-brake-thr-m 12.0`, this is
~10-25% measurement uncertainty at the threshold boundaries. Events well above/below threshold are
classified reliably; events near threshold (e.g., a 7.5 m late brake at high speed) may be
reclassified on a higher-rate re-run of the same lap.

**Caveat assumption:** the ±25 ms estimate assumes a sharply-onset brake event (longitudinal G
rising steeply through the threshold). For this user's current setup (Elantra N + Pagid RSL2),
front brake G rises rapidly enough that the assumption holds. For gradual brake applications
(low-G threshold-crossing on a shallow G ramp), threshold-crossing detection is more sensitive to
sample density — actual onset uncertainty could exceed ±25 ms. This is unlikely to be relevant in
practice for the current car/pad combination but should be revisited if pads change.

**When to flag in notes §6:**
If the source session sampling rate < 30 Hz AND any late_brake or early_brake event in `events.csv`
falls within ±20% of its threshold (i.e., late_brake events between 5.6 m and 8.4 m, or
early_brake events between 9.6 m and 14.4 m), include this caveat in §6 (template defined in §5.4
below).

### 4.3 Relative event detection thresholds

Five thresholds govern relative event detection (deviation from reference lap):

- `--late-brake-thr-m 7.0` — brake onset ≥ 7 m later than reference lap → `late_brake` event
- `--early-brake-thr-m 12.0` — brake onset ≥ 12 m earlier than reference lap → `early_brake` event
- `--overslow-thr-ms 1.2` — Vmin slower by ≥ 1.2 m/s vs. reference → `overslow` event
- `--weak-exit-thr-ms 1.5` — Vexit slower by ≥ 1.5 m/s vs. reference → `weak_exit` candidate
- `--weak-exit-adecel-g 0.25` — combined with weak-exit-thr-ms, requires acceleration ≥ this

**Interactions with `--brake-thr-g` / `--brake-onset-thr-g`:**

The relative thresholds operate on the absolute brake-onset position (`s_brake_onset` in
`corner_cards.csv`), which depends on `--brake-onset-thr-g`. If the absolute brake-onset threshold
is mis-calibrated (e.g., too sensitive), `s_brake_onset` will be noisy across laps, and relative
late/early brake detection will fire spuriously.

Diagnostic: if `events.csv` shows late_brake AND early_brake events on the same corner across
adjacent laps, the absolute `--brake-onset-thr-g` is likely picking up noise or accelerator-lift
events instead of true brake onsets. Manual intervention: tighten `--brake-onset-thr-g` to −0.18
or −0.20.

---

## 5. Tier 2 detection — signals and response messages

After the pipeline runs, scan the outputs for each Tier 2 condition. Each detected condition gets
a flag added to §6 (Data quality notes) of `claude_session_notes.md` using the literal message
templates below.

If no Tier 2 conditions are detected, omit §6 entirely from the notes (per claude_session_notes.md
structure: §6 is conditional, only appears when there's something to flag).

### Multi-condition Section 6 composition rule

When multiple Tier 2 conditions trigger for the same session, §6 of `claude_session_notes.md`
must contain ALL applicable flags, not just the last one. Each condition becomes its own bullet
or paragraph, concatenated. Order from most to least consequential:

1. **Auto-tune exhausted** (turn count outside target range — interpretation may be structurally
   wrong)
2. **Auto-tune at boundary** (turn count at edge or one-off — calibration borderline, interpretation
   valid)
3. **Few timed laps** (sample size limits stability conclusions)
4. **Low sampling rate with near-threshold brake events** (event classification has measurable
   uncertainty)
5. **Low source-CSV row count** (data volume concern but not blocking)

The subsections below are ordered to match this consequence ranking.

### 5.1 Auto-tune exhausted without converging

**Detection:** count distinct turns in `corner_cards.csv`. If the count falls OUTSIDE
[target_min, target_max] (i.e., outside [12, 16] for the wrapper default), condition fires. When
auto-tune exhausts all three stages, it falls back to base parameters per
[detect.py:684-689](trackcoach/detect.py#L684) — these may produce out-of-range turn counts.

**Section 6 message template:**

> *"Auto-tune couldn't find a parameter combination landing in the target turn range [12, 16].
> Final turn count: NN. Final params used: q=Q, min_gap_m=MM m, prom_mult=PP, post_merge_gap_m=PM m.
> Turn detection may be significantly miscalibrated for this layout. Consider:
> (a) inspecting the trajectory in track_layout_apexes.png if plots were generated, or
> (b) re-running with manual --apex-height-quantile and --min-turn-gap-m values from a known-good
> prior session's apex_params.json."*

(Substitute `NN`, `Q`, `MM`, `PP`, `PM` with actual values from `apex_params.json` and turn count.)

### 5.2 Auto-tune at or near range boundary

**Detection:** read `apex_params.json` and count distinct turn numbers in `corner_cards.csv`. Two
sub-variants based on exact value:

- **At-edge variant fires when:** turn count == `--apex-target-min` (12) OR turn count ==
  `--apex-target-max` (16)
- **Near-edge variant fires when:** turn count == `--apex-target-min` + 1 (13) OR turn count ==
  `--apex-target-max` - 1 (15)

For SOWS Speed Ventures CCW (~13 natural turns), the near-edge variant is expected to fire often
on successful runs — it is informational tracking metadata, not an alarm.

**At-edge template (12 or 16) — strong warning:**

> *"Auto-tune landed on K=NN turns, exactly at the [lower|upper] boundary of the target range
> [12, 16]. Auto-tune likely ran out of better options before falling back here. Apex detection
> may be [under-resolving|over-resolving]; consider re-running with [--apex-target-min 10 |
> --apex-target-max 18] if expected turn count for the run layout is different."*

(Substitute `NN`, choose `lower`/`upper` based on which edge, and choose corresponding
under/over-resolving + retune suggestion.)

**Near-edge template (13 or 15) — informational:**

> *"Auto-tune landed on K=NN turns, one short of the [lower|upper] boundary of target range
> [12, 16]. Likely the natural turn-resolution for this data, not a forced fit. Interpretation
> is valid; flagged for awareness so cross-session drift in turn count near the boundary is
> visible."*

(Substitute `NN` and choose `lower`/`upper`.)

### 5.3 Few timed laps after warmup/cooldown filter

**Detection:** count distinct lap_number values in `corner_cards.csv`. If count < 3, condition
fires. (Lap counts in `corner_cards.csv` already exclude warmup/cooldown if `--keep-warmup-cooldown`
was not set, which is the wrapper's default.)

**Section 6 message template:**

> *"Only N timed laps analyzed (after warmup/cooldown filter). Stability metrics in §4 are noisy
> with this sample size — treat per-corner consistency reads as indicative rather than conclusive."*

(Substitute `N` with actual lap count.)

### 5.4 Low sampling rate with near-threshold brake events

**Detection:** compute median timestamp delta from the input CSV (or read from pipeline log).
If median dt > 0.033 s (sampling < 30 Hz) AND any late_brake or early_brake event in `events.csv`
falls within ±20% of its threshold (late_brake between 5.6 m and 8.4 m, OR early_brake between
9.6 m and 14.4 m), condition fires.

**Section 6 message template:**

> *"Brake event classification precision caveat: this session was logged at NN Hz (vs ~60 Hz
> typical). Brake-onset timing has ±25 ms resolution, translating to ~1-2 m distance uncertainty.
> N events flagged near the late/early threshold boundary should be treated as classification
> hints rather than firm calls."*

(Substitute `NN` with actual sampling rate and `N` with count of near-threshold events.)

### 5.5 Low source-CSV row count

**Detection:** captured during Tier 1 validation in SKILL.md Step 2 if 1000 ≤ rows < 3000. (Below
1000 rows is a Tier 1 hard-refuse, not a Tier 2 flag.)

**Section 6 message template:**

> *"Source CSV had only NN rows — fewer than ~3 laps at typical 20 Hz logging. Lap-to-lap pattern
> read in §4 is based on a small sample; classification calls in §3 (driver/setup/consistency) are
> less reliable than usual."*

(Substitute `NN` with row count.)

### 5.6 SUPPRESSED — missing G-sensor

The "missing G-sensor" Tier 2 case from earlier skill design discussion is **NOT applicable** to
this user's data. RaceChrono Pro always provides calculated G-channels (`combined_acc`,
`lateral_acc`, `longitudinal_acc` — all marked `calc` in the source annotation row). 100% column
coverage was verified across all three 2026-04-04 sessions.

Do NOT generate a "missing G-sensor" flag in §6. This is not a fallback condition for this user's
RaceChrono setup — it's a permanent baseline.

If a future user's data legitimately lacks G-sensor columns (different logger, different export
format), revisit this suppression. For MVP scope (sows-coach for this user), suppress unconditionally.
