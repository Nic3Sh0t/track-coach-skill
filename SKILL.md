---
name: sows-coach
description: >
  Analyze track driving telemetry CSVs from Streets of Willow Springs (CCW layout) sessions.
  Runs the TrackCoach pipeline to produce corner-by-corner data, event detection, and lap-to-lap
  stability metrics, then interprets the outputs with track-specific coaching insight — identifying
  whether issues are driver errors, car setup problems, or consistency gaps, and what to focus on
  next session. Use when the user provides a track driving CSV (lap times, GPS, speed, G-forces)
  and asks for analysis, coaching feedback, or wants to understand why they're slow or inconsistent
  at specific corners. Do NOT use for generic CSV data analysis, non-track motorsport data (drag,
  autocross without GPS), or tracks other than SOWS CCW.
---

# sows-coach

A coaching layer over the TrackCoach pipeline, scoped to Streets of Willow Springs CCW. Reads four
output CSVs plus `apex_params.json` and writes a persistent `claude_session_notes.md` interpreting
the session in coaching terms.

## File layout (relative to project root)

```
.claude/skills/sows-coach/
├── SKILL.md                                  # this file (workflow runbook)
├── scripts/
│   ├── run_sows_analysis.sh                  # pipeline wrapper (strip + preprocess + run)
│   └── strip_racechrono_preamble.py          # RaceChrono raw-export preamble stripper
└── references/
    ├── interpretation_playbook.md            # how to read CSVs, classification framework, notes synthesis
    ├── pipeline_parameters.md                # flag selection, Tier 2 detection, parameter advice
    └── sows_ccw_guide.md                     # SOWS CCW track guide, vehicle context, per-corner reference
```

Sessions accumulate at `<project_root>/sessions/YYYY-MM-DD-session-N/`. Intermediate stripped/processed
CSVs persist at `<project_root>/Data/processed/`.

## Workflow

Execute these steps in order when triggered. Pause for the user only at Step 3 (prelude Q&A). All
other steps run without interrupting unless an error blocks progress.

### Step 1 — Identify the CSV path

If the user's prompt includes a path to a track CSV (relative or absolute), use it directly.
If no path is provided, ask: *"What's the path to the CSV you want analyzed?"*

Do not glob, guess, or assume the user means a file in the working directory. Wait for an explicit path.

### Step 2 — Tier 1 validation (fail fast, pre-pipeline)

Before asking prelude questions, validate that the CSV is plausibly track telemetry. Cheap checks
only — the wrapper does deeper validation downstream.

1. **File exists** at the given path. If not → tell the user and ask for a correction.
2. **Has GPS + speed columns.** Read the first ~15 lines (account for possible RaceChrono 9-line
   preamble: if line 1 contains "RaceChrono", look at lines 10+ instead). Verify case-insensitive
   presence of:
   - A column matching any latitude alias: `lat`, `latitude`, `GPS_Lat`, `Latitude (deg)`, etc.
   - A column matching any speed alias: `speed`, `Speed (mph)`, `speed_m/s`, `vel`, etc.

   On missing columns, refuse with the precise message variants below:
   - **Missing latitude only:** *"Couldn't find a latitude column (expected `lat`, `latitude`, `GPS_Lat`, etc.). If your lat column has a different name, tell me which one to use with --lat-col."*
   - **Missing speed only:** *"Couldn't find a speed column (expected `speed`, `Speed (mph)`, etc.). If your speed column has a different name, tell me which one to use with --speed-col."*
   - **Missing both:** *"This doesn't look like track telemetry — I can't find latitude or speed columns. Expected something like `lat`/`latitude`/`GPS_Lat` for position and `speed`/`Speed (mph)`/etc. If your columns use different names, tell me which column is which and I'll pass them as --lat-col / --speed-col overrides."*

3. **Row count check.** Count data rows (excluding RaceChrono preamble + header + units rows).
   - **< 1000 rows** → HARD REFUSE: *"Only N rows — less than a single lap at typical logging rates. This file looks incomplete or corrupted. Check the source."*
   - **1000–2999 rows** → continue, but record a `low_row_count` flag for §6 of the notes.
   - **≥ 3000 rows** → continue normally.

If validation passes, proceed to Step 3.

### Step 3 — Ask the two prelude questions

Send Q1 and Q2 in a single message. Wait for the user's reply. If the user gives a non-answer
(e.g., "I dunno"), record the non-answer verbatim and proceed without re-prompting.

**Q1 (focus):**
> What were you focused on this session? Pick one or describe in your own words:
> (a) specific corner work [which corners, what aspect]
> (b) technique work [trail-braking, throttle application, vision]
> (c) consistency drill [doing the same lap the same way]
> (d) exploration [pushing new limits, trying different lines]
> (e) just driving / no specific focus

**Q2 (what's different):**
> What's different from last time? Include anything that might affect the data, not just car changes:
> - Setup: tire pressures, pads, alignment, fuel load, any swaps
> - Tires: approximate cumulative heat cycles or track hours on this set
> - Conditions: track temp (rough is fine: cold/cool/warm/hot), wet/dry, recent rain
> - If nothing meaningful has changed, just say "same as last."

Save both answers verbatim — they get embedded in §1 of the notes and Q2 feeds drift attribution
in §3.

### Step 4 — Determine outdir

Default: do NOT compute the outdir manually. The wrapper handles auto-increment of
`sessions/YYYY-MM-DD-session-N/` when invoked without an explicit outdir argument.

Override: only pass an explicit outdir to the wrapper if the user requested a specific path
(e.g., for re-runs against a known directory).

### Step 5 — Run the pipeline wrapper

Invoke from project root:

```bash
bash .claude/skills/sows-coach/scripts/run_sows_analysis.sh <csv_path>
```

The wrapper handles strip → preprocess → pipeline with all SOWS-locked flags. It prints the
chosen outdir and the paths of intermediate stripped/processed CSVs in its end-of-run summary.
Capture the outdir from that summary for use in subsequent steps.

### Step 6 — Handle pipeline failure (Tier 3)

If the wrapper exits non-zero or the pipeline raises mid-run:
- Surface the stderr/traceback verbatim to the user. Do not paraphrase.
- Do not retry automatically with different parameters.
- Ask the user whether to retry with different flags (point them to `references/pipeline_parameters.md`)
  or whether to inspect the data manually.

### Step 7 — Read pipeline outputs

From the outdir produced by the wrapper, read all five required artifacts:
- `corner_cards.csv`
- `events.csv`
- `stability_report.csv`
- `top_issues.csv`
- `apex_params.json`

Capture for §2 of the notes:
- Path of the input CSV (raw, before strip/preprocess)
- Path of the outdir
- Apex params (q, min_gap_m, prom_mult, post_merge_gap_m) from `apex_params.json`
- Lap count (distinct lap_number values in `corner_cards.csv`, after warmup/cooldown filter)
- Turn count (distinct turn values in `corner_cards.csv`)

### Step 8 — Drift comparison: tire-compound-gated sibling search

**Resolve the active tire compound for this session:**
1. Default = the current tire compound recorded in `references/sows_ccw_guide.md` §2.
2. Override = if the user's Q2 answer explicitly mentions a tire compound change (a tire-name
   string appears, e.g., "switched to PS4S", "back on R888R"), use the new compound instead.
3. The resolved compound MUST be a bare compound name only (e.g., `RE71RS`, `PS4S`, `R888R`),
   no decoration like `(3 sessions old)` or `255-wide`. Format rule per decision #42.

**Find the drift comparison sibling:**
1. Glob `<project_root>/sessions/*/claude_session_notes.md` excluding the current session's outdir.
2. For each candidate sibling, read its §2 and extract the line containing
   `Active tire compound: <value>`.
3. Filter to siblings whose extracted compound exactly matches the current session's compound
   (strict string match per decision #42).
4. Pick the most recent matching sibling by lexicographic dirname sort.
5. **If no matching sibling exists** (e.g., this is the first session on a new compound):
   §3 of the notes says: *"No prior session with matching tire compound found for drift comparison.
   Prior sessions on [list of compounds seen, if any] treated as historical archive."*
6. **If the most recent matching sibling is NOT the immediate previous session** (intervening
   non-matching sessions exist between them): §3 of the notes prefixes the drift narrative with:
   *"Drift comparison: [sibling-id] (prior [compound] run on YYYY-MM-DD). Note: [N] intervening
   sessions on other compounds (spanning YYYY-MM-DD to YYYY-MM-DD) are not in this comparison.
   Driver state, tire aging, and track/seasonal changes during that gap may affect interpretation."*

### Step 9 — Detect Tier 2 conditions

Per `references/pipeline_parameters.md` §5, scan the outputs for each Tier 2 condition. Record
which conditions fire — they get included in §6 of the notes with the response messages defined
in the playbook reference. Conditions to check:
- Auto-tune at edge (turn count == 12 or == 16)
- Auto-tune exhausted (turn count outside [12, 16])
- Few laps (< 3 timed laps after warmup/cooldown filter)
- Sampling rate < 30 Hz on the input session (brake-event timing precision caveat per decision #49)

Note: the "missing G-sensor" Tier 2 case from earlier discussion does NOT apply to this user's
data — RaceChrono always provides calculated G-channels; permanent context per decision #38/#48.

### Step 10 — Load interpretation references

Before synthesizing notes, load:
- `references/interpretation_playbook.md` — always loaded (contains the classification framework,
  CSV-reading heuristics, and notes-synthesis rules)
- `references/sows_ccw_guide.md` — always loaded (skill is SOWS-scoped per the description trigger;
  contains track context, vehicle context, per-corner reference data, and confidence-gap markers)

### Step 11 — Determine notes length, then synthesize

Per `references/interpretation_playbook.md` §5, classify the notes length tier based on session
characteristics:
- **Detailed (≥2000 words)** — triggered by any of:
  3+ top_issues above severity threshold; new classification category triggered for first time;
  PB refreshed during session; significant drift vs previous session; user Q1 focus contradicts
  the data signal.
- **Compact (≤800 words)** — clean session, consistency aligned with stated Q1 focus, no drift.
- **Medium (~800–1500 words)** — default for everything else.

Synthesize the 6-section notes structure as defined in `references/interpretation_playbook.md`,
organized around corners (not CSV sources). Section 4 must open with the 1–2 paragraph session
overview before diving into per-corner analysis (per decision #15).

### Step 12 — Write claude_session_notes.md

Write the synthesized notes to `<outdir>/claude_session_notes.md`.

Required: §2 (Run configuration) MUST include a line in the exact format
`Active tire compound: <CompoundName>` so future drift comparisons can locate this session via the
parser in Step 8.

### Step 13 — Respond to the user

Give a brief conversational response (≤100 words):
- Where the notes file was written (full path)
- Which length tier was chosen and a one-line reason
- One sentence headline of the most important finding from §4 or §5
- Closing pointer: *"Read the notes file for the full breakdown."*

Do not paste the notes content into the chat reply. The notes are a persistent artifact in the
outdir; the chat response is a pointer, not a duplicate.

## Refusal conditions (recap)

The skill should refuse, not best-effort, when:
- The CSV is not from SOWS CCW (per the description's "Do NOT use for..." exclusions)
- Tier 1 validation fails (missing GPS/speed columns, < 1000 rows)
- The user provides no CSV path after being asked

Refuse cleanly with a specific reason. Do not attempt generic analysis as a fallback —
uncalibrated interpretation is worse than no interpretation.
