# Harness adoption report — 2026-12-15 (v1.9.0)

## Changes covered

- Foldable subscription folders + Local VPNs group in the web page and Mac app.
- Shared country-flag inference (`CountryFlag.swift`, page `ZLTFlags`).
- Right-click/long-press/⋯ action menus on config, link and subscription rows.
- Phone page filter, counts, updated clock, larger targets and auto-refresh guard.
- Mac hover/active row tint and cleaner row actions.

## Regression tests and gates

- `ZLTApp/Tests/main.swift` — Swift parser + flag fixtures (24 checks).
- `ZLTApp/Tests/web_parser_test.js` — real page script in a DOM stub (23 checks).
- Run `./ZLTApp/Tests/run.sh` and `python3 script/check_harness.py` before every
  push (the GitHub credential available here cannot push workflow-file changes).
- `script/check_harness.py` — version/web/API/menu/shell drift checks.

## Verified locally

- `./ZLTApp/Tests/run.sh` — Swift 24/24, web 23/23, `sh -n` / `dash -n` pass.
- `python3 script/check_harness.py` — passed.
- `./ZLTApp/build.sh` — built and installed v1.9.0 (build 17).
- Live router: `act=version` web 5; desktop + mobile screenshots inspected;
  subscription folder expanded/collapsed; local filter test; page right-click
  Delete on `temp-config-a`; Mac right-click Delete on `temp-config-b`.
- Mac UI screenshots inspected: Local VPNs folder with country flags, collapsed
  subscription folder, visible ⋯ menus.

## Limits / follow-up

- Context menu appearance was verified through computed styles/DOM and clicks;
  the headless screenshot compositor showed stale pixels under the menu, so the
  final menu pixels should still be eyeballed in a normal browser.
- Delete actions deliberately keep the existing confirmation dialog.
- Only plain/base64 link-list subscriptions are parsed; Clash/YAML is not.
