# Cluttered link list, no flags, no row context menus

## Summary

After v1.8.0 the subscription feature worked but the Links tab became a flat pile
of filenames, with no visual grouping, no country cues and no right-click actions.
Configs and links looked inconsistent between the phone page and the Mac app.

## Root Cause

- Subscriptions and local links were rendered as one flat list. A large
  subscription made every other item hard to find.
- No shared country inference existed; labels like `🇺🇸 آمریکا` were only text,
  and server hostnames were not used to recognise a country.
- Rows had click-only buttons; the web page had no `contextmenu` or long-press
  handler, and Mac link/subscription rows had no `.contextMenu`.
- The page's 20 s status poll re-rendered the list and closed any open menu.

## Detection & Prevention

- `ZLTApp/Tests/web_parser_test.js` and `ZLTApp/Tests/main.swift` now lock the
  shared flag inference (existing emoji, Persian name, hostname token, neutral
  unknown).
- `script/check_harness.py` requires collapsible group markup, Local VPNs,
  context-menu helpers, Mac menu wiring and matching `web: 5` versions.
- `load()` pauses background refreshes while a context menu is open; the
  `setInterval` guard also skips while any modal/add sheet is open.
- Verified live with temporary configs: page right-click Delete (`temp-config-a`)
  and Mac right-click Delete (`temp-config-b`); all three user links, the large
  subscription and the active config remained untouched.
