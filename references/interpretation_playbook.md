# interpretation_playbook.md

## Purpose

This file is loaded by the sows-coach skill AFTER the pipeline runs. It contains:
- How to read each pipeline output CSV in coaching terms
- Session-overview synthesis patterns (feeds §4 opener of `claude_session_notes.md`)
- The 3-layer classification framework (Driver / Vehicle-state / External / Ambiguous)
- Drift attribution logic (cross-references `pipeline_parameters.md` §3.6)
- Recommendation prioritization, length-tier determination, and the confidence-gap-specific
  recommendation pattern that differentiates this skill

This file does NOT cover: pipeline parameters or wrapper flags (those live in
`pipeline_parameters.md`); SOWS track context, vehicle context, or per-corner reference data
(those live in `sows_ccw_guide.md`).

---

## 1. Reading the outputs

### 1.1 corner_cards.csv

**Schema:** `lap, turn, s_apex, s_brake_onset, Ventry, Vmin, Vexit, a_long_peak`

**What each column tells you in coaching terms:**

| Column | Coaching meaning |
|---|---|
| `lap` | Lap number from data; warmup/cooldown excluded by default (wrapper does not pass `--keep-warmup-cooldown`) |
| `turn` | Ordinal turn number from apex detection; same turn # across laps refers to the same physical corner |
| `s_apex` | Apex arc-length position; lap-to-lap variance here = **line variance** (driver picking different lines) |
| `s_brake_onset` | Brake-start position; lap-to-lap variance = **brake-point variance** |
| `Ventry` | Speed entering the corner. Largely determined by previous-straight pace + brake commitment. **Largely Racechip-independent** (per decision #32) |
| `Vmin` | Speed at apex. The single most diagnostic per-corner metric. **Racechip-independent**. Reflects driver commitment AND grip together |
| `Vexit` | Speed leaving the corner. In slower corners, **Racechip-inflated** (per decision #32). Discount when comparing this user's data against pre-Racechip references; normal-vs-normal interpretation OK |
| `a_long_peak` | Peak braking acceleration (G). Intensity of brake commitment for this corner |

**Reading patterns to look for:**

- **Lap-to-lap Vmin trend** (improving / flat / declining): driver progression across the session vs. fade
- **Vmin variance across laps** (IQR/median ratio): consistency at this corner — feeds §1.3 below
- **Ventry vs Vmin gap**: how much speed the driver scrubs in the corner. Big gap = late-braking heavy commitment; small gap = trail-braking smoother technique
- **Vexit vs Vmin gap**: how much speed gained back on exit. Indicator for throttle-application timing (combined with `a_long_peak` after apex)
- **s_brake_onset variance**: brake-point repeatability. Stable = consistent driver; varying = inconsistent or experimenting

### 1.2 events.csv

**Schema:** `lap, turn, type, [event-specific fields]`

**Event types** (per [detect.py](trackcoach/detect.py) and the wrapper's default thresholds):

| Type | Trigger | Coaching reading |
|---|---|---|
| `heavy_brake` | longitudinal G ≤ −0.28 | Committed braking. A few per lap is normal at SOWS (T1, T11, etc.); zero events all session = under-braking; events on every corner = threshold mis-set (see pipeline_parameters.md §4) |
| `conservative_entry` | High Vmin or low brake commitment vs reference lap | **Strong 3.A.2 (confidence gap) signal for this user** |
| `late_brake` | Brake onset ≥ 7 m later than reference (`--late-brake-thr-m`) | Could be skill (intentional later brake) OR noise. Look at Vmin: if Vmin held = good late brake; if Vmin dropped = forced overlap → skill issue |
| `early_brake` | Brake onset ≥ 12 m earlier than reference (`--early-brake-thr-m`) | **3.A.2 signal** — driver braked sooner than they could have |
| `overslow` | Vmin slower by ≥ 1.2 m/s vs reference (`--overslow-thr-ms`) | Strong 3.A.2 signal; also possible 3.B.2 (cold/worn tires) |
| `weak_exit` | Vexit slower by ≥ 1.5 m/s + acceleration ≤ 0.25 G | 3.A.1 (throttle-on too late) OR 3.B (loss of exit grip) |

**Frequency weighting** (over a typical 9-lap session):

- 1 occurrence: noise / circumstance — likely traffic (3.C.1) or one-off mistake; do not classify
- 2-3 occurrences: pattern emerging; tentative classification
- 4-5 occurrences (~half the session): solid pattern; classify with confidence
- 6+ occurrences (most of the session): systemic; classify and prioritize

**Cross-event combinations** (more diagnostic than single events):

| Combination on same corner across multiple laps | Most likely classification |
|---|---|
| `conservative_entry` + `overslow` | **3.A.2 confidence gap** (driver braking too early AND not committing at apex) |
| `late_brake` + Vmin held + good Vexit | 3.A.1 skill gain (intentional later-brake working) |
| `late_brake` + Vmin dropped + `weak_exit` | Bad skill choice OR 3.B grip loss — defer to ambiguous unless Q2 disambiguates |
| `early_brake` + low Vmin | **3.A.2** (cautious — brake early AND don't commit at apex) |
| `weak_exit` + low `a_long_peak` after apex | 3.A.1 throttle-on too late |

### 1.3 stability_report.csv

**Schema:** `metric, lap, value, median, iqr, std`

Each metric is per-corner per-feature (e.g., `T6_braking_distance`, `T6_apex_speed`).

**How to read:**

- **IQR is the workhorse** — robust to outliers (one traffic lap won't dominate). Use IQR over std for primary consistency reads.
- **IQR / median ratio** = normalized consistency; rough buckets:
  - < 5%: excellent consistency
  - 5-10%: good
  - 10-20%: noticeable variability
  - > 20%: high variability — strong **3.A.3 (consistency without directional bias)** signal
- **std vs IQR comparison**: if `std >> 1.5 × IQR`, you have outlier laps (likely traffic — cross-check 3.C.1 against known overtaking zones in `sows_ccw_guide.md` §3)
- **Per-corner concentration**: high IQR concentrated in one or two corners = those corners are **3.A.3**; spread across all corners = whole-session noise (data quality, conditions, or driver fatigue)

**Stable-but-wrong vs unstable-but-fast** — critical distinction:

| Pattern | Classification |
|---|---|
| Stable Vmin but well below user's PB Vmin for this corner | **3.A.2** (consistently leaving time at the apex) |
| Unstable Vmin that occasionally hits PB level | **3.A.3** (skill is there, repeat isn't) |
| Stable Vmin near PB | Converged — no classification needed; this corner is sorted |
| Unstable Vmin all below PB | Combined **3.A.1 + 3.A.3** (skill not solid AND not repeating) |

### 1.4 top_issues.csv

**Schema:** `turn, issue_type, severity, stability_score, composite_score`

**Composite formula** (per [analysis.py](trackcoach/analysis.py) and README):
`composite_score = (1 − stability_weight) × performance + stability_weight × stability_score`

With wrapper default `stability_weight = 0.3`, composite is 70% performance, 30% stability.

**When to trust the ranking:**

- Top 3 are usually high-confidence — both performance and stability evidence agree
- Beyond top 3, ranking gets noisy; treat as starting point, not gospel

**When to override the ranking:**

- If user's Q1 focus mentions a specific corner not in top 3, surface that corner anyway in §4 of notes
- If a top-ranked corner has only 1-2 laps of data (warmup or anomaly lap), discount its severity
- If user's Q2 mentions traffic at a specific corner, decay that corner's severity (it may be 3.C.1)
- If a top-ranked corner is in the T7-T11 zone (per decision #35: confidence-gap × overtaking overlap), default to ambiguous classification before reading severity at face value

### 1.5 apex_params.json

**Field list and drift attribution table:** see `pipeline_parameters.md` §3.6. Do not duplicate
parameter-domain knowledge here — that file is canonical for "what does q rising by 0.03 mean."

**For interpretation purposes (this file's domain):**

The chosen apex params are a **data signature** for the session. Comparison across sessions tells
you whether the data itself changed or just the driving. This is why §4 (drift attribution) needs
BOTH the parameter signature AND the user's Q2 answer — they are independent diagnostic axes.

For session-overview synthesis (§2 below), apex_params drift complements Vmin/laptime drift —
together they distinguish "data changed" from "driver changed."

---

## 2. Session overview patterns (feeds §4 opener in claude_session_notes.md)

The §4 opener (per decision #15) is 1-2 paragraphs synthesizing the session at the level above
per-corner detail. It should establish:
- How good was the day overall
- What trend across laps
- What patterns visible only in aggregate

Three pattern dimensions to cover:

### 2.1 Fastest-vs-median lap gap

Compute per-lap times by summing corner-segment durations from `corner_cards.csv` per `lap_number`,
or use device-reported lap times if available.

| Gap | Pattern reading |
|---|---|
| Fastest within 1% of median | Highly consistent session, no big outlier (good day or no peak) |
| Fastest 1-3% better than median | Normal — one or two strong laps standing out |
| Fastest 3-5% better than median | Noticeable peak performance; likely a learning moment or specific lap with everything aligned |
| Fastest > 5% better than median | Either a true PB outlier or single anomalously good lap; worth distinguishing in §4 (was it traffic-clear conditions, or a real breakthrough?) |

### 2.2 Fade patterns

Look for systematic time progression across laps:

| Pattern | Likely cause |
|---|---|
| Improving across laps | Warmup curve dominates; tires building heat (matches user's stated ~5-lap RE71RS warmup) |
| U-shape (fast middle laps, slower at both ends) | Classic for RE71RS — cold early, overheated late |
| Declining across laps | Tire degradation OR driver fatigue OR fuel-load reduction (rare for SOWS short sessions) |
| Flat across laps | No fade in either direction; either no peak found or session was uniformly hot enough that warmup completed before lap 1 |

**Tentative for this user (RE71RS, MVP one-track-day sample):** fade signature is currently
under-characterized. The 2026-04-04 PM session showed flat-ish pace across 9 laps (94-104s range,
no clear fade). Refine fade interpretations across more sessions; flag explicitly when patterns
are inferred from <3 sessions of data.

### 2.3 Pace arc patterns

The arc through the session (settling in, peaking, falling off) tells you about driver state and
car state simultaneously:

- **Settle-in pattern**: lap 1-2 slower as driver re-acclimates; lap 3+ at session pace
- **Peak-and-decline**: laps 3-5 fastest, laps 7+ slower (driver fatigue or tire degradation)
- **Cold-then-warmed**: lap 1 very slow (cold tires), laps 2-3 still warming, lap 4+ at pace
- **Sustained**: no clear arc, pace consistent across laps (suggests very controlled driving or
  short session)

For the §4 opener: identify which pattern the session most resembles and call it out before diving
into per-corner analysis. This frames the per-corner findings (e.g., if it's a "cold-then-warmed"
session, weak Vmin in laps 1-3 is expected and not a coaching issue).

---

## 3. Classification framework (3-layer model)

The core diagnostic question for each corner with notable signal: **which layer is the cause on?**

Layers are NOT mutually exclusive — a corner can have a driver issue compounded by a vehicle-state
issue. **Default to ambiguous (3.D) when evidence supports multiple layers without clear
disambiguation.**

**Tentative status (decision #27):** the data-signal-to-classification mappings throughout this
section are TENTATIVE for v1. They reflect best-current-judgment based on the user's stated driver
profile and the TrackCoach output structure. Refine these mappings over the first 5-10 real
sessions; if a session's interpretation feels miscalibrated, flag it for a future revision of this
file.

### 3.A Driver layer

#### 3.A.1 Skill gap

The driver doesn't yet know how to execute the technique, OR knows but cannot execute reliably.

**Data signals:**
- Consistent under-performance vs user's PB on a specific corner (Vmin systematically low, Vexit
  systematically low)
- User's Q1 didn't mention this technique as a focus area
- Other corners requiring similar technique show similar under-performance
- For this user specifically: throttle-on too late is the canonical 3.A.1 — appears in events.csv
  as `weak_exit` + low Vexit + `a_long_peak` magnitude (deceleration phase) extending past the apex

**Recommendation pattern:** practice the technique. May involve sim drills, video review, or
instructor input.

#### 3.A.2 Confidence gap (FIRST-CLASS CITIZEN — the distinguishing category for this user)

The driver CAN execute (in sim, on smoother days, at lower stakes) but isn't executing now due to
fear, unfamiliarity, ramp-up state, or self-preservation. **This is THE distinguishing category
for this user — sim-real confidence gap is the dominant pattern per decision #23.**

**Data signals:**
- `conservative_entry` events on multiple laps at the same corner
- `early_brake` events on multiple laps
- `overslow` events at corners where the user has prior PB references showing they CAN go faster
- Vmin systematically below PB at confidence-flagged corners (per `sows_ccw_guide.md` §4
  confidence-gap markers)
- Pattern intensifies at user-specific confidence-gap corner types (per decision #34, encoded in
  `sows_ccw_guide.md` §4):
  - **Type A (speed-fear, high consequence)**: T8-T10
  - **Type B (visual/blind corner fear)**: T6 The Bowl
  - **Type D (sequential-decision fear)**: T2-T4, T7-T11
  - **Type E (sim-to-real layout unfamiliarity)**: T2-T4, T7-T12

**Critical distinction from 3.A.1:** in 3.A.2, OTHER laps or PRIOR sessions show the driver
hitting the higher commitment level. The skill is in the toolkit; it isn't being deployed in this
session.

**Recommendation pattern:** sim-rehearse-then-apply-incrementally. See §5.5 for the full pattern.
This is NOT the same as "practice more" — telling the user to practice a technique they already
have in sim is the wrong instruction and wastes their sim-built knowledge.

#### 3.A.3 Consistency without directional bias

The driver can do it but can't repeat it.

**Data signals:**
- High IQR / median ratio (>15-20%) on Vmin or s_brake_onset for a specific corner
- Median is reasonable (NOT systematically low like in 3.A.2) — the AVERAGE is fine, the SPREAD
  is bad
- The fastest lap shows the corner done correctly; slower laps don't
- No directional bias: deviations are scattered (some too fast, some too slow), not one-sided

**Recommendation pattern:** focused consistency drill. Targeted practice on holding the same line,
brake-point, throttle-position through this corner consistently across multiple laps. Q1 type (c)
"consistency drill" is the natural fit if the user wants to address 3.A.3 next session.

### 3.B Vehicle-state layer

#### 3.B.1 Setup issue

**MVP conservative posture (per decision #23 and `sows_ccw_guide.md` §2):** the skill flags
possibility, NEVER asserts. The user does not currently diagnose setup from telemetry — relies on
visual inspection and live tire pressure data.

**Data signals (suggestive, NOT diagnostic):**
- Vmin uniformly low across MOST corners (not just one) → elevated understeer hypothesis
  (consistent with this user's noted balance tendency per `sows_ccw_guide.md` §2)
- Strong difference between similar-character corners (e.g., T1 and T13 both fast sweepers, but
  Vmin much lower at one) → MAYBE setup, MAYBE driver — defer to ambiguous

**Skill response:** surface as a hypothesis, ALWAYS phrase as "consider checking [tire pressure /
camber / etc.]" or "the data is consistent with [X setup hypothesis], but telemetry alone can't
confirm — check visually." NEVER assert "you have understeer" or "your camber is wrong."

#### 3.B.2 Tire thermal / cumulative state

Distinct from setup because the data signature is **time-evolving** across the session, not static.

**Data signals:**
- **Cold-tire signature**: first 2-3 laps' Vmin uniformly low across most corners; recovers around
  lap 4-5 (matches user's stated ~5-lap warmup for RE71RS)
- **Overheated signature**: late-session Vmin gradual decline across most corners; `weak_exit`
  events emerging late
- **End-of-life cumulative degradation**: session-over-session, Vmin trending down at all corners
  with no skill explanation, AND user reports many sessions on the same tire set

**For this user (MVP):** tire wear context is HIGH attention because the RE71RS sample size is
very small (1 track day, 3 sessions as of April 2026). Cumulative degradation patterns won't be
confidently identifiable until 2026 mid-season after several more track days. Until then, surface
tire-thermal hypotheses tentatively and prefer the cold-tire signature read (which has a clear
data signature) over end-of-life claims (which require longitudinal data we don't have yet).

### 3.C External layer

#### 3.C.1 Traffic / passing dynamics

This user runs in point-by passing groups (Speed Ventures). Single-lap anomalies are often
traffic-driven, not skill-driven.

**Data signals:**
- One lap with anomalous Vmin (low) or anomalous Vexit (very low) at a SPECIFIC corner, while
  adjacent laps at the SAME corner are normal
- Pattern: low Vmin at one corner + low Vexit at the SAME corner + recovery on next corner
  = letting someone past in a known overtaking zone
- Cross-reference `sows_ccw_guide.md` §3 known overtaking zones (T5 Chicane → T6 straight,
  T13 → T1 main straight, T11 → T12, T7 → T8): if the anomaly is in one of these zones, traffic
  is the leading hypothesis

**Critical interaction with confidence-gap corners (per decision #35):** T7-T11 is BOTH a
confidence-gap zone AND an overtaking zone. Single-lap anomalies in T7-T11 should default to **3.D
(ambiguous)** rather than confidently picking traffic vs. confidence — UNLESS Q2 disambiguates
("got passed at T8 lap 5") OR the pattern across laps is clear (consistent at all laps = not
traffic; one-off = could be either).

**Skill response:** when classifying as 3.C.1, surface the lap-by-lap pattern in §4 of notes so
the user can confirm with their memory of the session.

#### 3.C.2 Other external

Dirty track, wind, weather. Data signals are generally diffuse and hard to attribute. For MVP,
treat as 3.D (ambiguous) unless Q2 explicitly mentions an external factor.

### 3.D Ambiguous

Multiple layers/categories supported by the data. Honest refusal to classify.

**When to use:**
- Single lap anomaly that COULD be traffic OR confidence OR skill — without more context, can't
  tell
- Whole-session pattern that COULD be tire grip OR setup hypothesis OR driver fatigue
- T7-T11 region default (per above) without Q2 disambiguation
- Any time the data supports two layers approximately equally

**Skill response:** phrase explicitly as "this could be X or Y; the data alone doesn't
distinguish. To confirm: [user-actionable check]." NEVER fabricate confidence.

**This category is critical.** A skill that confidently misclassifies is worse than one that says
"I can't tell from this alone." Default to ambiguity when in doubt — the cost of a wrong
classification (user works on the wrong thing next session) exceeds the cost of an honest "two
hypotheses, here's how you'd disambiguate."

---

## 4. Drift attribution

Drift comparison is gated by tire-compound matching (per skill workflow Step 8 and decisions
#41-43). When a same-compound sibling exists, §3 of notes reports drift; this section guides the
attribution.

**Two domains of drift signal — synthesized together:**

| Domain | Source | Lives in |
|---|---|---|
| Driving / conditions | User's Q2 answer (tire wear, temp, setup change, etc.) | This file (§4 below) |
| Data quality | `apex_params.json` drift (q, min_gap_m, etc.) | `pipeline_parameters.md` §3.6 (canonical) |

**Always read both.** Comparing both domains lets you distinguish "data is different" from "driver
is different." This is the synthesis point — pull the parameter-domain knowledge from
`pipeline_parameters.md` §3.6 and combine with Q2 here.

The four canonical drift attributions:

### 4.1 Drift likely tire/grip-related

**Q2 indicators:**
- User reports tire wear ("a few sessions older now," "third weekend on this set")
- User reports track temp change (cold/cool vs warm/hot)
- User reports recent rain or dirty track

**apex_params signature (cross-ref pipeline_parameters.md §3.6):**
- `min_gap_m` may shift if line changed (lower grip → wider line, different apex spacing)
- `q` may shift if GPS noise level changed with conditions (less common)

**§3 narrative pattern:**
1. Identify the apex_params delta (using the table in pipeline_parameters.md §3.6)
2. Tie to the Q2 grip-affecting change
3. Conclude: drift is consistent with grip change; driving-state interpretation should be
   calibrated against this (i.e., don't attribute lower Vmin to confidence gap if grip is down)

### 4.2 Drift likely setup-change-related

**Q2 indicators:**
- Explicit setup deltas (pad swap, alignment change, pressure delta, fuel-load change)
- For this user: setup is currently stable — setup-change drift is uncommon for now

**apex_params signature:**
- Less likely to drive `apex_params` drift directly, since apex detection is geometric
- BUT if the setup change causes the driver to take a different line (e.g., new tires → tighter
  line), `min_gap_m` or apex spatial distribution may shift indirectly

**§3 narrative pattern:**
1. Identify the setup change from Q2
2. If `apex_params` also drifted, attribute to driver-line change driven by setup change
3. If `apex_params` did NOT drift, conclude setup change didn't reach the apex-detection level —
   driving-line is consistent across the change

### 4.3 Drift likely data-quality-related

**Q2 indicators: NONE.** User reports "same as last" or no relevant change.

**apex_params signature (the dominant signal here):**
- `q` changed by >0.03 (per pipeline_parameters.md §3.6) → data noise level changed
- `prom_mult` / `post_merge_gap_m` changed (Stage 3 reached) → auto-tune had to work harder; data
  was harder to interpret cleanly
- BUT lap times and Vmins are similar to prior session

**§3 narrative pattern:**
1. Note absence of Q2 drivers
2. Reference the `apex_params` drift signature
3. Hypothesize: sampling rate change (per pipeline_parameters.md §4.2 — this user's data shows
   20-60 Hz variance), GPS noise, or environmental data-collection difference (different phone
   position, different start time, etc.)
4. Recommend: confirm by checking the source CSV's sampling rate or reviewing the RaceChrono
   session log for that day

### 4.4 Drift unattributable

When neither domain provides a clean signal:
- Q2 reported nothing meaningful different
- `apex_params` is similar to prior session
- BUT pace dropped or stability degraded

**This is the honest "I don't know" case.** §3 should say so explicitly:

> *"Drift detected (lap times slower by N%, Vmin lower at corners X, Y, Z), but no clear
> attribution path. Q2 reported no setup/condition change; apex_params signature is stable,
> suggesting data is comparable. Possibilities: undisclosed driver state (fatigue, distraction),
> an unreported environmental factor, or genuine driving regression. Recommend checking session
> memory for anything unusual; if nothing comes to mind, treat as variance noise and revisit if
> the pattern persists into the next session."*

**NEVER fabricate a cause.** Drift without attribution is itself information — the user can use
"unattributed drift" as a signal to be more deliberate next session.

---

## 5. Recommendations (feeds §5 of claude_session_notes.md)

### 5.1 Notes length determination

Per decision #37, classify into one of three length tiers based on session characteristics. Apply
this BEFORE writing the notes — it affects how much detail goes into §4 (analysis) and §5
(recommendations).

**Detailed (≥2000 words)** — triggered by ANY of:
- 3+ items in `top_issues.csv` with severity above threshold (top three composite_scores all
  "high severity")
- New classification category triggered for the first time in this user's session history
  (especially first explicit identification of 3.A.2 confidence gap on a specific corner)
- PB refreshed during this session (any lap faster than the prior PB recorded in
  `sows_ccw_guide.md` §4)
- Significant drift vs previous session (apex_params delta exceeds the thresholds in
  pipeline_parameters.md §3.6, OR a session-overview fade pattern flagged)
- User's Q1 focus contradicts the data signal (e.g., user said "consistency drill" and data
  shows high IQR — explain the gap explicitly)

**Compact (≤800 words)** — triggered by ALL of:
- Session is "clean" — no top_issues above severity threshold, no Tier 2 conditions
- Stability pattern aligned with stated Q1 focus
- No drift against previous session

**Medium (~800-1500 words)** — default for all other cases.

**What each mode means in practice:**
- **Detailed**: each top issue gets its own paragraph with classification + recommendation;
  session overview is fuller (covers all three §2 dimensions); per-corner analysis covers all
  corners with notable signal (not just the top 3)
- **Compact**: top 1-2 issues only, brief recommendations, no per-corner exhaustive list
- **Medium**: the natural balance — top 2-3 issues, session overview hitting the most relevant
  pattern, per-corner analysis on the corners that matter

### 5.2 Prioritization heuristics

For §5 of notes (1-3 prioritized actionable items):

1. **Order by impact, not by severity in top_issues.csv.** Composite score is a ranking metric;
   impact-on-next-session is judgment. Often the highest-composite corner isn't the
   highest-leverage to fix first.

2. **Prefer 3.A.2 (confidence gap) over 3.A.1 (skill gap) for prioritization** when both are
   present. Confidence-gap items have a faster path to improvement (the sim already encodes the
   skill) — quick wins are motivating and maintain session-to-session momentum.

3. **Avoid recommending more than 3 items.** Track sessions are mentally taxing; the user can
   carry 1-3 things into the next session reliably. More than that = nothing gets focus.

4. **Each recommendation must be specific.** Bad: "improve T6". Good: "at T6, target 1 m/s higher
   Vmin by extending threshold-brake 5 m later — same approach you use in iRacing."

5. **Bias toward items the user said they were working on (Q1).** If Q1 was "trail-braking" and
   one recommendation is about throttle-on, demote the throttle-on item unless it's clearly
   higher-impact. Honor the user's stated focus unless the data screams otherwise (in which case,
   see §5.3 below).

### 5.3 Tying recommendations to Q1 focus

Three Q1 alignment scenarios:

**Q1 and data agree** — user said "trail-braking work" and data shows trail-braking issues at T3,
T6:
- Recommendations should center on T3 and T6 trail-braking specifically
- Use the user's stated framing (don't substitute different vocabulary)
- This is the easy case — Detailed mode not required

**Q1 and data partially disagree** — user said "trail-braking" but data shows the bigger issue is
throttle-on at T11:
- Surface BOTH in §4 — acknowledge the user's stated focus AND surface the data-driven finding
- §5 prioritization: data-driven item gets priority IF impact is materially higher; otherwise
  honor Q1
- Be explicit in §5: *"You focused on trail-braking and the data shows X about that. The larger
  time loss this session was throttle-on at T11 — worth addressing both."*

**Q1 and data fully disagree** — user said "consistency drill" but data shows no consistency issue
and a new confidence-gap pattern emerged at T8:
- This is a Detailed-mode trigger
- Explicitly walk through the gap: *"You focused on consistency, and the data shows you achieved
  that — IQR was X% across all corners, well within the 'good' range. The new finding is unrelated
  to your stated focus: T8 Vmin pattern suggests you're leaving N seconds there to confidence."*
- Don't pretend the user's stated focus didn't matter — but elevate the new finding visibly

### 5.4 When to recommend no specific change

If the session was clean, the data says so, and Q1 focus was met:
- §5 can simply say "continue current approach" or "consolidate the gain"
- DO NOT manufacture corner-specific recommendations just to have something in §5
- Compact-mode notes suffice; detailed is over-engineering when there's nothing to fix

**Worked-example template** (use this phrasing rather than a flat "no change recommended" — the
softer framing distinguishes "no data-flagged change" from "no improvement possible at all" and
gives forward-looking options that preserve the user's agency):

> *"No skill-level change flagged by the data for this session. The session reads as technically
> clean against your current baseline. If you're looking for a focus area to practice, the data
> doesn't point at one — consider either lap-time consistency drills, or an explicit goal for next
> session (e.g., 'try T3 brake 5 m later to collect new data')."*

This is the mature behavior. A lot of coaching pressure comes from feeling like every session
needs improvement. If the data shows convergence at a corner, calling it out as "no change needed"
is more useful than fabricating a tiny fix that the user has to mentally weigh against real issues.

### 5.5 Confidence-gap-specific recommendation pattern

When a corner is classified as **3.A.2 (confidence gap)**, the recommendation FORMAT differs from
the 3.A.1 default. Use this pattern:

> *"At [corner] you had [observation: e.g., conservative_entry on 4 of 9 laps, Vmin averaging
> X m/s vs your prior PB Vmin of Y m/s for this corner]. The technique is in your toolkit (you
> execute it in iRacing). For next session: [specific incremental ask: e.g., target a brake point
> 5 m later at this corner; aim for Vmin Z m/s, halfway between current and your PB]. Don't try to
> close the gap entirely in one session — 30-50% closure is success. The constraint is fear, not
> skill."*

This pattern explicitly:
- Names the data observation (with specific numbers from `corner_cards.csv`)
- Affirms the technique is known (cross-references the user's sim experience)
- Gives a SPECIFIC incremental target (not "go faster")
- Calibrates expectations (no full-closure pressure — sets realistic next-session goal)
- Names the constraint correctly (fear, not skill — the framing matters for the user's mental
  approach)

**This is the differentiating output of the skill.** Generic coaching tools don't distinguish
3.A.1 from 3.A.2; if every issue is treated as 3.A.1 (practice more), the user under-utilizes
their sim-built knowledge AND gets the wrong mental model of why they're slow at that corner.

**On "PB Vmin" reference data:** for MVP, `sows_ccw_guide.md` §4 contains anchor PB data for T6,
T12, T13 only (per decision #33). For other corners, substitute "your prior best Vmin in this
session" or "your sim sense of pace at this corner" rather than fabricating a PB reference. As
sows_ccw_guide.md §4 accumulates real-session data, switch to the recorded PB references per
corner.
