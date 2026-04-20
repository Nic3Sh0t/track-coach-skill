#!/usr/bin/env python3
"""Strip the RaceChrono Pro v10.x metadata preamble from raw exports.

RaceChrono Pro exports begin with a session-metadata preamble:
    Line 1: "This file is created using RaceChrono Pro v10.x.x ..."
    Lines 2-8: key,value metadata (Format, Session title, Track name, etc.)
    Line 9: blank
    Line 10: data column header (timestamp,fragment_id,lap_number,...)
    Line 11: units row (unix time,,,s,m,m,m,deg,...)
    Line 12: source/sample-rate annotations (,,,,,100: gps,calc,200: obd,...)
    Line 13+: data rows

The TrackCoach pipeline (via tools/preprocess_data.py) expects input where
the data column header is on line 1; its existing logic handles the units
and source rows that follow.

This script strips the preamble (lines 1-9) and writes the rest verbatim.

Idempotent: if no RaceChrono preamble is detected, the input is passed
through unchanged.

Usage: strip_racechrono_preamble.py <input.csv> <output.csv>
"""
import sys
from pathlib import Path

PREAMBLE_MARKER = "RaceChrono"


def find_data_header_line(lines):
    """Return the index of the line that looks like the data column header.

    The header is identified by containing latitude, longitude, and timestamp
    columns simultaneously (case-insensitive, whitespace-stripped).
    """
    for i, line in enumerate(lines):
        cols = [c.strip().lower() for c in line.split(',')]
        if 'latitude' in cols and 'longitude' in cols and 'timestamp' in cols:
            return i
    return None


def main():
    if len(sys.argv) != 3:
        print(
            "Usage: strip_racechrono_preamble.py <input.csv> <output.csv>",
            file=sys.stderr,
        )
        sys.exit(2)

    input_path = Path(sys.argv[1])
    output_path = Path(sys.argv[2])

    if not input_path.exists():
        print(f"ERROR: input file not found: {input_path}", file=sys.stderr)
        sys.exit(1)

    with open(input_path, 'r', encoding='utf-8', errors='replace') as f:
        lines = f.readlines()

    has_preamble = any(PREAMBLE_MARKER in line for line in lines[:10])

    if has_preamble:
        header_idx = find_data_header_line(lines)
        if header_idx is None:
            print(
                f"ERROR: detected RaceChrono preamble but could not locate "
                f"data header (line containing latitude+longitude+timestamp) "
                f"in {input_path}",
                file=sys.stderr,
            )
            sys.exit(1)
        output_lines = lines[header_idx:]
        print(
            f"Stripped {header_idx} preamble lines from {input_path.name}",
            file=sys.stderr,
        )
    else:
        output_lines = lines
        print(
            f"No RaceChrono preamble detected in {input_path.name}; "
            f"passing through unchanged",
            file=sys.stderr,
        )

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with open(output_path, 'w', encoding='utf-8') as f:
        f.writelines(output_lines)

    print(f"Wrote {len(output_lines)} lines to {output_path}", file=sys.stderr)


if __name__ == '__main__':
    main()
