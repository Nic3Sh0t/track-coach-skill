# track-coach-skill

A Claude skill that interprets track driving telemetry into personalized 
coaching narratives, scoped to Streets of Willow Springs (CCW layout).

## What this is

This repository contains the skill files that plug into Claude Code to 
analyze track telemetry. The skill layers domain knowledge (the track, 
the car, the driver's self-reported tendencies, tire and setup context) 
on top of a telemetry analysis pipeline to produce coaching-style session 
notes rather than raw numerical reports.

The skill is designed around one specific driver's track day workflow and 
is not general-purpose. The architecture, however, is reusable: the 
three-layer classification framework (driver / vehicle / external), 
tire-compound-gated session drift comparison, and the sim-to-real 
confidence-gap category are patterns that generalize to other track and 
driver pairings with adaptation.

## Structure

- `SKILL.md`, skill entry point and workflow runbook
- `scripts/`, telemetry preprocessing and pipeline invocation
- `references/`, domain knowledge
  - `pipeline_parameters.md`, parameter rationale and Tier 2 signal detection
  - `interpretation_playbook.md`, three-layer classification framework, 
    notes synthesis rules, drift attribution logic
  - `sows_ccw_guide.md`, track context, vehicle context, driver context, 
    per-corner reference data, confidence-gap markers

## Pipeline dependency

The skill invokes a separate TrackCoach pipeline (corner detection, 
lap-over-lap stability analysis, event detection) which lives at 
https://github.com/Nic3Sh0t/Mini-Track-Coach. The skill handles output 
interpretation; the pipeline handles numerical analysis. The two are 
designed to compose.

## Status

Architecturally complete and validated end-to-end against real track day 
data (three sessions from a 2026-04-04 Streets of Willow Springs run). 
Production-ready for the author's personal track-day workflow. A 
documented backlog of refinements exists from validation findings.
