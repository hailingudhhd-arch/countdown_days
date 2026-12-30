# Runtime Verification Evidence

`runtime_evidence.py` validates five-platform runtime evidence manifests.

Rules:
- `passed` requires: commit, `environment.os`, non-empty launch log, at least
  one valid PNG screenshot, non-empty step commands/logs, all steps `passed`.
- `failed`, `blocked`, `not_run` require a concrete `reason` and are never
  treated as passed.
- `--allow-partial` validates a single-platform manifest (used by CI jobs).
- Screenshots must be real PNG files captured from the running app; logs must
  come from the actual launch/step commands.

Current checked-in evidence:
- `docs/evidence/runtime/host-vm-2026-12-30/manifest.json` records the Linux VM
  reality: all five platforms are `blocked` because the host has no clang++/GTK
  dev headers, no Android SDK/emulator, and cannot host Xcode or Windows builds.
  This is a reproducible blocker record, not a runtime pass.

Workflow template: `tool/ci/runtime-five-platform-workflow.yml`.
