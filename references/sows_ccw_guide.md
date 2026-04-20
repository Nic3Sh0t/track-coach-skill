# sows_ccw_guide.md

## Purpose

This file is loaded by the sows-coach skill when SOWS CCW analysis is confirmed (which is always,
given the skill's SOWS-restrictive description). It encodes:
- This driver's profile, experience level, and known patterns
- This driver's vehicle context (car, tires, brake pads, alignment, ECU mods)
- SOWS CCW track context (post-2025 remap layout, surface, mental map, overtaking zones)
- Per-turn reference data with confidence-gap markers and (where available) PB anchor data
- Cross-corner patterns (deferred for v2)

This file does NOT cover: pipeline parameters or wrapper flags (see `pipeline_parameters.md`); CSV
interpretation logic, classification framework, or recommendation patterns (see
`interpretation_playbook.md`).

**MVP scope (per decision #6):** populated for one driver (Laurence) on one track (SOWS CCW
post-2025 remap). Future generalization (other tracks, other drivers) requires forking this file
or restructuring — not a current concern.

---

## 1. Driver context (Laurence)

- **Experience**: intermediate track driver, 4 days at Streets of Willow Springs CCW. No real
  track experience at any other circuit.
- **Self-identification**: (b) past-beginner, working toward advanced; (e) cares about lap times
  as measure of progress.
- **Instruction history**: first-timer lead-follow coaching at first track day (two sessions),
  plus one in-car ride-along session. No subsequent professional coaching. Primary learning path:
  self-directed + sim racing.
- **Sim background**: serious iRacing user (direct-drive wheel, high-end pedals). Sim-to-real
  confidence gap is a dominant pattern (see `interpretation_playbook.md` §3.A.2).
- **Sim-to-real skills the user is comfortable with in sim but tends to under-deploy in real
  (per decision #34, Q4.2)**:
  - Late braking
  - Trail braking
  - High-speed corner-exit full throttle
  - Curb commitment

  When a corner shows a 3.A.2 confidence-gap signature involving any of these techniques, the
  recommendation pattern in `interpretation_playbook.md` §5.5 should explicitly invoke the user's
  iRacing experience as the latent skill source.

- **Tentative top three driver errors** (from self-assessment; refine with real session data per
  decision #27):
  1. **Braking too early** — primarily §3.A.2 confidence gap manifestation
  2. **Apexing too early** — mix of §3.A.1 skill and §3.A.2 confidence
  3. **Throttle-on too late** — primarily §3.A.1 skill gap

- **Run group**: point-by passing at Speed Ventures events. Single-lap anomalies may be
  traffic-driven (see `interpretation_playbook.md` §3.C.1).

---

## 2. Vehicle context

- **Car**: 2024 Hyundai Elantra N, DCT automatic (no shift-related errors encoded per decision #28)

- **Tires (current)**: Bridgestone RE71RS, 200TW semi-slick, stock 245/35R19 size
  - Tire wear context: current set has ~several thousand street miles + 3 track sessions (as of
    April 2026)
  - Warmup behavior: takes ~5 laps to reach full grip from cold start (morning session)
  - Thermal behavior: no clear fade signature observed in first track day; sample size small —
    refine with more sessions
  - PB lap achieved in 2026-04-04 PM session after a 2-lap warmup on already-heated tires

- **Tires (historical)**: Michelin Pilot Sport 4S HN before RE71RS swap. Ran 11 sessions
  (approx 20 min / 10 laps each) on the PS4S set before switching. PS4S data is historical
  archive only; not active baseline (per decision #31 / Part A2).

- **Brake pads**: Pagid RSL2 front, stock rear. Full bite from lap 1 after yellow warmup. No fade
  observed, no ABS intervention. Consistent brake points across session.

- **ECU**: Racechip GTS piggyback (installed). No separate track ECU. Power increase affects
  straight-line top speed and slower-corner exit speed; does not meaningfully affect Vmin (per
  decision #32 / Part A3).

- **Alignment**: −2.5° front camber, −2.1° rear camber

- **Balance tendency (Q2.5 = a)**: mild understeer across most corners. If Vmin is uniformly low
  across fast corners, understeer hypothesis is elevated; recommend checking front tire pressure /
  camber as setup diagnostic path (per `interpretation_playbook.md` §3.B.1 — surface as
  hypothesis, never assert).

- **Mods beyond above**: front camber bolts only (enabling the −2.5° front setting). No
  coilovers, wheels, LSD changes, cooling, sway bars, roll cage, seat/harness changes.

- **Setup diagnosis capability**: this user currently does NOT diagnose setup issues from
  telemetry alone. Relies on visual inspection and live tire pressure readings. Skill should flag
  setup possibilities but never assert them (per decision #23's 3.B.1 "MVP conservative" note).

### Active tire compound (used by drift-comparison sibling search per SKILL.md Step 8)

> **Active tire compound: RE71RS**

This bare compound name is the source-of-truth for the tire-compound field embedded in §2 of
`claude_session_notes.md` (per decisions #41–43). When a future session changes compound, update
this line AND ensure the user's Q2 answer reflects the change so the skill resolves correctly.

### Session inventory

- **RE71RS track sessions recorded**: 2026-04-04 — 3 sessions. All on the same RaceChrono setup
  (sampling rate variable per decision #48: AM ~58 Hz / 9 laps, midday ~58 Hz / 8 laps,
  PM 20 Hz / 9 laps; PB achieved in PM session). Sample size for RE71RS baseline: one track day /
  three sessions as of this skill version.
- **PS4S track sessions recorded (historical archive)**: 2025-06 (one or more sessions);
  2025 summer or fall (`Data/ss_v3_processed.csv`, exact date not recalled). Same device. PS4S
  data does NOT participate in drift comparison per decision #31; retained for historical
  reference only.

---

## 3. Track context — SOWS CCW (post-2025 remap)

- **Layout**: Streets of Willow Springs, counter-clockwise (CCW) direction, post-2025 remap
  layout.

- **Remap changes** (per Q3.2, known to this user): layout changes to some turns, pavement
  changes, curb changes. Debut was September 2025, not August.

- **Turn count**: ~13 major corners in the Speed Ventures CCW configuration (T1 big-outside +
  T5 Chicane variant). Auto-tune target range `[12, 16]` is calibrated for this.

- **Naming conventions**: this user refers to corners by T-number. Only exception: T6 has the name
  "The Bowl" (an infinite-radius-variable corner, the signature corner of the track).

- **Corner layout variants** (event-organizer decisions):
  - **T1 area**: Speed Ventures uses T1 (outside line, larger radius). T1A is the inside alternate
    variant, NOT used at this user's events.
  - **T5 area**: Speed Ventures uses T5 Chicane (single chicane). 5A → 5B is the alternate route,
    NOT used at this user's events.

- **Surface**: high-desert, abrasive pavement, large seasonal temperature swing (approximately
  60-70°F track temp winter, 110°F+ track temp summer).

- **Elevation**: unknown public data on remap-version elevation profile. Treat as effectively flat
  unless data suggests otherwise.

- **Mental map of corner sequence** (Q3.3):
  - **T1 → T5 Chicane**: weight-transfer setup phase. About getting the car settled and positioned
    for the middle of the lap.
  - **T6 The Bowl**: the pivot corner. Variable-radius, the signature corner, can make or break
    a lap.
  - **T7 → T11**: rhythm section. Flow through this section matters more than individual corner
    peaks.
  - **T12 → T13**: launch setup for the main straight. Exit speed priority is very high —
    compromises here cost a full straight.

- **Known overtaking zones** (Q3.4):
  - **Primary**: T5 Chicane → T6 straight; T13 → T1 main straight
  - **Secondary**: T11 → T12 section; T7 → T8 section
  - **Note for skill**: isolated single-lap anomalies in these zones deserve extra scrutiny as
    potentially traffic-driven rather than skill-driven (see `interpretation_playbook.md` §3.C.1).

---

## 4. Per-turn reference

**Field schema per turn:**
- **Character**: brief description of the corner if known; "TBD" otherwise
- **Anchor reference (RE71RS, this driver)**: PB-lap Vmin/Ventry/Vexit if available; "TBD" otherwise
- **Common driver errors here**: specific patterns observed; "TBD" until session data accumulates
- **Confidence-gap likelihood**: LOW / MEDIUM / HIGH / VERY HIGH, derived from decision #34 marker
  types (A=speed-fear, B=visual/blind, C=physical-boundary, D=sequential-decision, E=sim-to-real
  layout unfamiliarity)
- **Setup-sensitivity flags**: which setup parameters most affect this corner; "TBD" otherwise
- **Notes from past sessions**: empty in MVP; accumulates with use
- **Variant note**: for corners with A/B variants where this user only runs one

**Anchor data status (per decision #33):** T6 (The Bowl), T12, and T13 are designated PB-anchor
corners. Their Vmin/Ventry/Vexit values are TBD until Stage 3 runs the pipeline on
`Data/raw/2026-04-04-session-3-PM-PB.csv` and the PB lap is identified. Once available, populate
these three corners with the PB-lap values, labeled as "PB reference, not target ceiling." All
other corners: per-corner reference accumulates over the first 5-10 real sessions per decision
#33's hybrid strategy.

### Stage 3 anchor fill protocol

For each of the three anchor corners (T6, T12, T13), execute this protocol after the Stage 3
pipeline run completes:

1. **Identify the PB lap.** `corner_cards.csv` does NOT contain a per-lap time column — lap
   timing must be computed from the processed input CSV (e.g.,
   `Data/processed/2026-04-04-session-3-PM-PB_processed.csv`):

   ```
   For each distinct lap_number L:
       lap_time(L) = max(elapsed_time | lap_number == L) - min(elapsed_time | lap_number == L)
   PB_lap = argmin(lap_time across all L)
   ```

   Confirm against device-reported PB if available in the RaceChrono session summary. Note: the
   2026-04-04 PM session has 9 timed laps + 1 cooldown stub (lap 10 = ~4s); the cooldown stub
   should be excluded automatically by the pipeline's warmup/cooldown filter, but verify the PB
   isn't a partial lap before locking it in.

2. **Verify turn numbering alignment.** Turn numbers in `corner_cards.csv` are 1-based ORDINALS
   from apex detection (per [detect.py:443](trackcoach/detect.py#L443)
   `for turn_idx, apex_s in enumerate(apex_s_list, start=1)`). Auto-tune may detect 12-16 turns
   depending on the data; the user's mental T-numbering (T1, T2, ..., T13) may or may not align
   1:1 with these ordinals.

   To verify alignment for the anchor corners specifically: cross-reference each ordinal turn's
   `s_apex` value with the SOWS CCW track layout (the user's mental map in §3) — T6 The Bowl
   should be at roughly the middle of the lap (after T5 Chicane), T12 should be the second-to-last
   apex, T13 the last. If ordinal numbering doesn't align, recalibrate the mapping before
   extracting anchor values.

3. **Extract anchor values.** From `<outdir>/corner_cards.csv`, find the row where
   `lap == PB_lap` AND `turn == <verified ordinal for this corner>`. Read these three fields
   (units m/s for all three):
   - `Ventry` → fill the Ventry slot in the corresponding anchor corner entry below
   - `Vmin`   → fill the Vmin slot
   - `Vexit`  → fill the Vexit slot

4. **Label the values.** Each filled anchor entry must be labeled as
   `"PB reference (RE71RS, 2026-04-04 PM, lap <PB_lap>), not target ceiling"` — the PB is a
   ceiling the user approaches, NOT a floor they should exceed (per decision #33).

**T7-T11 ambiguity overlap (per decision #35):** the T7-T11 region is BOTH a confidence-gap zone
AND an overtaking zone. Single-lap anomalies in this region default to ambiguous classification
in `interpretation_playbook.md` §3.D unless Q2 disambiguates.

---

### T1

- **Character**: First corner after main straight; outside-line variant (Speed Ventures uses this).
- **Anchor reference (RE71RS, this driver)**: TBD — populate from real sessions
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: LOW (no markers from decision #34)
- **Setup-sensitivity flags**: TBD; possibly front-pressure-sensitive given high entry speed
  (suggestive only — verify visually per §2 setup-diagnosis policy)
- **Notes from past sessions**: empty in MVP
- **Variant note**: T1A inside-line variant not used at this user's events

### T1A (alternate, NOT this user's layout)

- **Character**: Inside-line variant of T1 area, tighter radius
- **All other fields**: TBD — not this user's layout. If a session unexpectedly contains T1A data
  (event organizer change), the skill should flag this as an unrecognized corner rather than
  silently treating as T1.

### T2

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: HIGH (Type D sequential-decision + Type E sim-to-real layout
  unfamiliarity)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP

### T3

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD (per user self-assessment, "braking too early" and "apexing
  too early" tendencies likely manifest here)
- **Confidence-gap likelihood**: HIGH (Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP

### T4

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: HIGH (Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP

### T5 Chicane (this user's variant)

- **Character**: Single chicane configuration (Speed Ventures uses this). End of the
  weight-transfer setup phase per §3 mental map; transitions into the T6 pivot.
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: LOW (no markers from decision #34)
- **Setup-sensitivity flags**: TBD; chicanes generally rear-roll-stiffness-sensitive (this user's
  setup has no roll-stiffness mods)
- **Notes from past sessions**: empty in MVP
- **Variant note**: 5A → 5B alternate route not used at this user's events
- **Overtaking zone**: T5 Chicane → T6 straight is a primary overtaking zone — single-lap Vmin
  anomalies on the exit may be traffic-driven (see §3.C.1)

### 5A → 5B (alternate, NOT this user's layout)

- **Character**: Two-turn sequential alternative to T5 Chicane
- **All other fields**: TBD — not this user's layout. Same flag-as-unrecognized policy as T1A.

### T6 The Bowl  ⚓ ANCHOR CORNER — POPULATED (Stage 3)

- **Character**: Variable-radius pivot corner; the signature corner of the track. Per §3 mental
  map, this is THE corner that can make or break a lap.
- **Anchor reference (RE71RS, this driver)** — populated per Stage 3 anchor fill protocol.
  Ordinal turn in PM PB `corner_cards.csv`: turn 6 (s_apex = 1243.2 m, mid-lap position verified):
    - **Ventry: 21.09 m/s**
    - **Vmin: 19.75 m/s**
    - **Vexit: 19.96 m/s**
    - **PB lap reference**: 2026-04-04 PM session, lap 4 (laptime 94.517 s)
    - **Label**: *"PB reference (RE71RS, 2026-04-04 PM, lap 4), not target ceiling"*
    - **Caveat**: ordinal-to-T alignment is assumed 1:1 based on PM's 13-turn detection. AM
      (12 turns) and midday (11 turns) sessions would have different ordinal numbering for the
      same physical corner. Future cross-session comparison should align by `s_apex` proximity,
      not ordinal index. See decision #60 Stage 4 backlog.
- **Common driver errors here**: TBD; given it's a variable-radius corner, line-choice errors
  (apex too early, line not adapted to changing radius) are likely
- **Confidence-gap likelihood**: HIGH (Type B visual/blind corner fear — variable radius means
  the apex location is not visually obvious until late in the corner, which triggers cautious
  driving for this user)
- **Setup-sensitivity flags**: TBD; variable-radius corners are roll-couple sensitive
  (this user's setup has no roll-couple adjustability)
- **Notes from past sessions**: empty in MVP

### T7

- **Character**: First corner of the T7-T11 rhythm section per §3 mental map.
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: HIGH (Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **T7-T11 overlap note**: confidence-gap zone AND overtaking zone (T7 → T8 secondary). Default
  single-lap anomalies to ambiguous classification per decision #35.

### T8

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: VERY HIGH (Type A speed-fear + Type D + Type E — three markers)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **T7-T11 overlap note**: confidence-gap zone AND overtaking zone (T7 → T8 secondary). Default
  single-lap anomalies to ambiguous classification per decision #35.

### T9

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: VERY HIGH (Type A + Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **T7-T11 overlap note**: confidence-gap zone. Default single-lap anomalies to ambiguous
  classification per decision #35.

### T10

- **Character**: TBD
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: VERY HIGH (Type A + Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **T7-T11 overlap note**: confidence-gap zone. Default single-lap anomalies to ambiguous
  classification per decision #35.

### T11

- **Character**: Last corner of the T7-T11 rhythm section.
- **Anchor reference**: TBD
- **Common driver errors here**: TBD
- **Confidence-gap likelihood**: HIGH (Type D + Type E)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **T7-T11 overlap note**: confidence-gap zone AND overtaking zone (T11 → T12 secondary). Default
  single-lap anomalies to ambiguous classification per decision #35.

### T12  ⚓ ANCHOR CORNER — POPULATED (Stage 3)

- **Character**: Determines main-straight exit speed via the T12 → T13 launch sequence per §3
  mental map. Strategic weight is high.
- **Anchor reference (RE71RS, this driver)** — populated per Stage 3 anchor fill protocol.
  Ordinal turn in PM PB `corner_cards.csv`: turn 12 (s_apex = 1914.2 m, second-to-last apex
  verified):
    - **Ventry: 23.36 m/s**
    - **Vmin: 18.52 m/s**
    - **Vexit: 19.14 m/s**
    - **PB lap reference**: 2026-04-04 PM session, lap 4 (laptime 94.517 s)
    - **Label**: *"PB reference (RE71RS, 2026-04-04 PM, lap 4), not target ceiling"*
    - **Caveat**: session-level brake-onset `iqr` at T12 was 28.5 m — unusually wide. ENE wind
      (17 mph sustained, gusts 26 mph) is a plausible environmental confound on brake-point
      consistency at this strategic corner. The Vmin/Ventry/Vexit values above are from the
      single PB lap and should not be confused with the session-aggregate pattern. See PM session
      notes §4 and §6.
- **Common driver errors here**: TBD; given strategic weight, "throttle-on too late" (this user's
  3.A.1 canonical error) is high-impact here
- **Confidence-gap likelihood**: MEDIUM (Type E sim-to-real layout unfamiliarity only)
- **Setup-sensitivity flags**: TBD
- **Notes from past sessions**: empty in MVP
- **Overtaking zone**: T11 → T12 section is a secondary overtaking zone — single-lap anomalies on
  T12 entry may be traffic-driven from a T11 pass

### T13  ⚓ ANCHOR CORNER — POPULATED (Stage 3)

- **Character**: Final corner before start/finish; the most strategically important corner on the
  lap (sets up the entire main straight).
- **Anchor reference (RE71RS, this driver)** — populated per Stage 3 anchor fill protocol.
  Ordinal turn in PM PB `corner_cards.csv`: turn 13 (s_apex = 2143.1 m, last detected apex on the
  lap):
    - **Ventry: 18.59 m/s**
    - **Vmin: 14.91 m/s** (tightest corner of the lap)
    - **Vexit: 15.62 m/s**
    - **PB lap reference**: 2026-04-04 PM session, lap 4 (laptime 94.517 s)
    - **Label**: *"PB reference (RE71RS, 2026-04-04 PM, lap 4), not target ceiling"*
    - **Caveat**: PM session top_issues ranked T13 at 5 (composite 14.69) with the highest
      `med_|d_Vmin|` of all ranked corners (1.37 m/s, iqr 0.87). Classified 3.A.3 in session
      notes — the skill is there, consistency is not. PB-lap values above represent the better
      end of that spread; session-aggregate typical numbers are lower.
- **Common driver errors here**: TBD; "throttle-on too late" again likely high-impact here
- **Confidence-gap likelihood**: LOW (no markers from decision #34)
- **Setup-sensitivity flags**: TBD; final-corner exit traction is rear-end-sensitive
- **Notes from past sessions**: empty in MVP
- **Overtaking zone**: T13 → T1 main straight is a primary overtaking zone — single-lap Vexit
  anomalies may be traffic-driven (letting someone past on exit costs the entire main-straight pace)

---

## 5. Cross-corner patterns

**Status: deferred for v2 per decision #36.**

This section will populate as cross-corner patterns emerge from real session analysis. Patterns
of interest (for future reference):

- **Rhythm patterns**: T1 Vexit → back-straight pace dependency; T6 The Bowl exit → T7-T11 rhythm
  setup; T12 → T13 → main-straight launch sequence
- **Fade patterns**: which corners suffer most from tire degradation in late session (typically
  the longest-loaded corners)
- **Confidence-gap cluster**: high-consequence corners as a coordinated group (T8-T10 speed-fear
  cluster; T2-T4 + T7-T11 sequential-decision cluster)
- **Setup-induced patterns**: if a setup change is made, which corners most reflect the change
  first (rare for this user's stable setup, but worth tracking when changes do occur)

**Population trigger:** when 5+ real RE71RS sessions have been analyzed by the skill, revisit
this section. Cross-session patterns require multi-session data to identify with confidence.
