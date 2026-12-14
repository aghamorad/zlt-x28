# Harness adoption report — 2026-12-14 (v1.8.0)

## Changes covered

- Shadowrocket/base64 VLESS parsing in `SingBox.swift` and `index.html`.
- Subscription add/refresh/delete in the router API, phone page, and Mac app.
- Edit menu in `App.swift` so Cmd-V/C/X/A/Z work.
- Router API test-config envelope for links added from the page.

## Regression tests and gates

- `ZLTApp/Tests/main.swift` — Swift parser fixtures (20 checks).
- `ZLTApp/Tests/web_parser_test.js` — real page script in a DOM stub (19 checks).
- Run `./ZLTApp/Tests/run.sh` and `python3 script/check_harness.py` before every
  push (the GitHub credential available here cannot push workflow-file changes).
- `script/check_harness.py` — version/web/API/menu/shell drift checks.

## Verified locally

- `./ZLTApp/Tests/run.sh` — Swift 20/20, web 19/19, `sh -n` / `dash -n` pass.
- `python3 script/check_harness.py` — passed.
- `./ZLTApp/build.sh` — built and installed v1.8.0 (build 16).
- Live router: `act=version` web 4; the supplied Shadowrocket link added through
  the Mac UI and appears as `vless-example-server-443`; subscription add/refresh/
  delete exercised through both UIs against a local HTTP subscription server.
- macOS UI: Edit > Paste invoked through the menu copied clipboard text into the
  Links field; screenshots of the Links card and Add subscription sheet inspected.

## Limits / follow-up

- The supplied link validates with `sing-box check`; connectivity was not switched
  on (the user's live tunnel was left untouched).
- Clash/YAML subscription formats are not parsed; plain and base64 link lists are.
- Router-side subscription fetch uses `curl` on the router; a blocked provider
  domain will report a clear error and leave existing links untouched.
