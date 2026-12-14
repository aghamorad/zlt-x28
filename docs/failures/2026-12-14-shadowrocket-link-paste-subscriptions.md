# Shadowrocket links, beeping Paste, subscription gap

## Summary

On 2026-12-14 a user could not add a valid VLESS Reality link to the ZLT Links tab,
and Cmd-V gave the macOS error sound in the Mac app. They also asked for provider
subscriptions and refresh. The router was healthy the whole time.

## Root Cause

1. **Link parser only knew the standard authority form.** The pasted link was
   Shadowrocket's export: `vless://<base64(auto:uuid@host:port)>?...` with
   `tls=1`, `peer`, `xtls=2`, `pbk`, `sid`, `fingerprint=`. Both `SingBox.parse`
   and the page's `buildLink` split on a literal `@` and therefore saw no userinfo,
   so they rejected it with "not a link this app can read". The link itself was
   correct; `sing-box check` accepted the equivalent config.
2. **No main menu.** The app calls `NSApplication` directly instead of using a
   SwiftUI `App` scene. Without an Edit menu there is no `paste:` action in the
   responder chain, so macOS beeps on Cmd-V.
3. **No subscription model or endpoints.** There was only one-link-at-a-time
   import. Adding the URL, fetching base64/plain lists, remembering ownership,
   refreshing, and removing a subscription needed router storage plus both UIs.

## Detection & Prevention

- `ZLTApp/Tests/main.swift` and `ZLTApp/Tests/web_parser_test.js` lock the exact
  Shadowrocket fixture, the standard VLESS regression, and base64/plain
  subscriptions. Run with `./ZLTApp/Tests/run.sh`.
- `script/check_harness.py` verifies `WEB_VERSION == requiredWebVersion`, the
  subscription endpoints/UI wiring, the Edit menu actions, and shell syntax.
- Live checks on 2026-12-14: added a Shadowrocket-format link from the Mac UI, added/refreshed/
  deleted a base64 subscription from the phone page and the Mac UI, and verified
  the router status lost only the subscription-owned links.

## Evidence

- Parser tests: Swift 20 passed, web 19 passed.
- App v1.8.0 installed in `Applications`; router `web: 4`.
- Router API add of the test link accepted and `sing-box check` passed.
