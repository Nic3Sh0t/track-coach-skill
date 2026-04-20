#!/usr/bin/env bash
# run_sows_analysis.sh — SOWS-scoped TrackCoach pipeline wrapper
#
# Pipeline (each step idempotent via mtime check):
#   [1/3] Strip RaceChrono Pro v10.x preamble
#   [2/3] Run TrackCoach preprocessor (column normalization, unit detection)
#   [3/3] Invoke trackcoach.pipeline with SOWS-locked flag set
#
# Usage:
#   run_sows_analysis.sh <raw_csv> [outdir]
#
# If [outdir] is omitted, auto-creates sessions/YYYY-MM-DD-session-N/ in the
# project root, with N auto-incrementing for same-day sessions.
#
# Intermediate stripped/processed CSVs live in Data/processed/ and are reused
# across runs when newer than upstream input (mtime comparison).

set -euo pipefail

# --- Self-locate: skill is at <project_root>/.claude/skills/sows-coach/scripts/ ---
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"

# --- Python resolution: prefer venv at <project_root>/.venv/, fall back to system python3 ---
if [[ -x "$PROJECT_ROOT/.venv/bin/python3" ]]; then
  PYTHON="$PROJECT_ROOT/.venv/bin/python3"
else
  PYTHON="python3"
fi

# --- Ensure trackcoach package is importable by any script we launch.
# Python prepends the script's directory (not CWD) to sys.path, so running
# `python tools/preprocess_data.py` cannot resolve `trackcoach.*` without help.
# Exporting PYTHONPATH=PROJECT_ROOT is the cheapest fix; `-m` invocations get
# it too, for defense-in-depth.
export PYTHONPATH="$PROJECT_ROOT${PYTHONPATH:+:$PYTHONPATH}"

# --- Argument validation ---
if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $(basename "$0") <raw_csv> [outdir]" >&2
  echo "" >&2
  echo "  <raw_csv>  Path to RaceChrono CSV (raw or already-stripped)." >&2
  echo "  [outdir]   Optional. Defaults to sessions/YYYY-MM-DD-session-N/" >&2
  echo "             under project root, auto-incrementing N." >&2
  exit 2
fi

RAW="$1"

if [[ ! -f "$RAW" ]]; then
  echo "ERROR: input CSV not found: $RAW" >&2
  exit 1
fi

# Resolve to absolute path so cd-into-project-root doesn't break references
RAW_ABS="$(cd "$(dirname "$RAW")" && pwd)/$(basename "$RAW")"
RAW_BASENAME="$(basename "$RAW" .csv)"

PROCESSED_DIR="$PROJECT_ROOT/Data/processed"
mkdir -p "$PROCESSED_DIR"
STRIPPED="$PROCESSED_DIR/${RAW_BASENAME}_stripped.csv"
PROCESSED="$PROCESSED_DIR/${RAW_BASENAME}_processed.csv"

# --- [1/3] Strip RaceChrono preamble (idempotent: strip script no-ops on already-clean input) ---
if [[ -f "$STRIPPED" && "$STRIPPED" -nt "$RAW_ABS" ]]; then
  echo "[1/3] Strip: skip (existing $(basename "$STRIPPED") is newer than raw)"
else
  echo "[1/3] Strip: $RAW_ABS -> $STRIPPED"
  "$PYTHON" "$SCRIPT_DIR/strip_racechrono_preamble.py" "$RAW_ABS" "$STRIPPED"
fi

# --- [2/3] TrackCoach preprocessor (column normalization, units, lap processing) ---
# Must run from project root for `from trackcoach.io_utils import ...` to resolve.
if [[ -f "$PROCESSED" && "$PROCESSED" -nt "$STRIPPED" ]]; then
  echo "[2/3] Preprocess: skip (existing $(basename "$PROCESSED") is newer than stripped)"
else
  echo "[2/3] Preprocess: $STRIPPED -> $PROCESSED"
  cd "$PROJECT_ROOT"
  "$PYTHON" tools/preprocess_data.py \
    --input "$STRIPPED" \
    --output "$PROCESSED"
fi

# --- Determine outdir ---
if [[ $# -eq 2 ]]; then
  # Explicit outdir provided
  OUTDIR="$2"
  case "$OUTDIR" in
    /*) ;;                                        # already absolute
    *)  OUTDIR="$PROJECT_ROOT/$OUTDIR" ;;          # relative -> resolve under project root
  esac
else
  # Auto-increment sessions/YYYY-MM-DD-session-N/
  TODAY="$(date +%Y-%m-%d)"
  SESSIONS_DIR="$PROJECT_ROOT/sessions"
  mkdir -p "$SESSIONS_DIR"
  N=1
  while [[ -d "$SESSIONS_DIR/$TODAY-session-$N" ]]; do
    N=$((N + 1))
  done
  OUTDIR="$SESSIONS_DIR/$TODAY-session-$N"
fi

mkdir -p "$OUTDIR"

# --- [3/3] Pipeline: SOWS-locked flag set per decision #8 ---
echo "[3/3] Pipeline: $PROCESSED -> $OUTDIR"
cd "$PROJECT_ROOT"
"$PYTHON" -m trackcoach.pipeline \
  --csv "$PROCESSED" \
  --outdir "$OUTDIR" \
  --preset sows_track \
  --apex-auto-tune \
  --apex-target-min 12 \
  --apex-target-max 16 \
  --analyze-issues \
  --topk 8 \
  --plot false

echo ""
echo "=========================================================="
echo "Pipeline complete."
echo "  Raw CSV:        $RAW_ABS"
echo "  Stripped CSV:   $STRIPPED"
echo "  Processed CSV:  $PROCESSED"
echo "  Outputs:        $OUTDIR"
echo "=========================================================="
echo ""
echo "Expected outputs in $OUTDIR:"
echo "  - corner_cards.csv"
echo "  - events.csv"
echo "  - stability_report.csv"
echo "  - top_issues.csv"
echo "  - apex_params.json"
