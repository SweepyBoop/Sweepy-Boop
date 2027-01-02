# SweepyBoop — Agent instructions

## Development workflow

- Make project changes in the repository checkout only. The developer handles deployment. Unless explicitly asked, do not run `update.sh` or `Update.ps1`, modify installed addon files, or request broader access to deploy.
- Reading installed files and SavedVariables for diagnostics is fine. Treat SavedVariables as data, never execute them, and do not commit account files or raw logs.
- Do not commit, push, or merge unless explicitly requested.
- Run relevant local checks when possible. Distinguish mock results from in-game validation and state what still needs live testing. See [SCRIPTS.md](SCRIPTS.md) for tooling.

## Environment

- Support both macOS and Windows. Use the matching root in [WoWInstallPaths.txt](WoWInstallPaths.txt) rather than hardcoding local paths.
- When available, use the sibling `wow-ui-source` checkout to verify Blizzard UI behavior. Match the source revision to the target client build; do not assume the checked-out revision matches.

## Implementation principles

- Prefer simple, event-driven solutions. Avoid unnecessary polling, timers, and speculative workarounds.
- Respect combat lockdown and secret-value restrictions. Never perform protected writes from ordinary Lua during lockdown.
- Keep gameplay logic shared between public and internal builds. Reserve `addon.internal` and `Internal/` for logging and diagnostics, not feature implementations. Verify that release TOC filtering retains gameplay modules.
- Build arena and aura features from Blizzard API contracts and SweepyBoop's own implementation patterns. Cite those sources in comments and documentation.

## Documentation

- Check [Docs/](Docs/) for relevant engineering notes before starting. Update the corresponding feature document when findings or implementation details change.
- When reviewing accumulated logs, record the last check time and the latest reviewed run per device and profile. Review new or extended runs without recounting unchanged ones.
- Keep feature-specific investigations in `Docs/`, user-facing information in [README.md](README.md), and durable repository-wide instructions here. Keep personal details and machine-specific paths out of this file.
