#!/usr/bin/env python3
"""Cheap drift checks for ZLT X28: versions, required UI wiring, shell syntax."""
from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


errors: list[str] = []


def check(condition: bool, message: str) -> None:
    if not condition:
        errors.append(message)


build = read("ZLTApp/build.sh")
version = re.search(r"CFBundleShortVersionString</key>\s*<string>([^<]+)", build)
build_no = re.search(r"CFBundleVersion</key>\s*<string>([^<]+)", build)
notes = read("RELEASE_NOTES.md")
top_note = re.search(r"^## ZLT X28 (\S+)", notes, re.M)
check(version is not None, "build.sh has a CFBundleShortVersionString")
check(build_no is not None, "build.sh has a CFBundleVersion")
check(top_note is not None, "RELEASE_NOTES.md has a version heading")
if version and top_note:
    check(version.group(1) == top_note.group(1),
          f"release notes version {top_note.group(1)} != build.sh {version.group(1)}")
check("1.11.0" in read("README.md"), "README download version matches 1.11.0")

cgi = read("ZLTApp/Resources/router/web/zlt.cgi")
model = read("ZLTApp/Sources/Model.swift")
page = read("ZLTApp/Resources/router/web/index.html")
app = read("ZLTApp/Sources/App.swift")
singbox = read("ZLTApp/Sources/SingBox.swift")
views = read("ZLTApp/Sources/Views.swift")
flag_code = read("ZLTApp/Sources/CountryFlag.swift")

web_version = re.search(r"^WEB_VERSION=(\d+)", cgi, re.M)
req_version = re.search(r"requiredWebVersion = (\d+)", model)
check(web_version is not None and web_version.group(1) == "8",
      "router page web version is 8")
check(req_version is not None and req_version.group(1) == "8",
      "Mac app expects web version 8")
if web_version and req_version:
    check(web_version.group(1) == req_version.group(1),
          "router and app agree on the web version")

for needle, where, name in [
    ("HTTP_X_ZLT_INTENT", cgi, "browser power changes require control intent"),
    ("vpn_off", cgi, "browser API exposes global Off"),
    ("sms_json", cgi, "router exposes read-only SMS inbox API"),
    ("tabSms", page, "phone page has an SMS inbox tab"),
    ("loadSms", page, "phone page loads SMS messages"),
    ("SMSView", views, "Mac app has an SMS inbox view"),
    ("Repair VPN Controls", views, "Mac setup has the control repair path"),
    ("Uninstall Engine", views, "Mac setup offers confirmed uninstall"),
    ("reinstallPairedEngine", model, "maintenance uses the paired router connection"),
    ("Resources/router/uninstall.sh", build, "signed app bundles the uninstall worker"),
    ("powerState", page, "browser chooses Off without trusting the selected tab"),
    ("/usr/bin/vpn power ", model, "Mac uses the global engine command"),
    ("sub_add", cgi, "router saves subscriptions"),
    ("sub_fetch", cgi, "router fetches subscriptions"),
    ("sub_delete", cgi, "router deletes subscriptions"),
    ("#ZLT-TEST#", cgi, "router accepts the test-config envelope"),
    ("Add a subscription", page, "phone page can add subscriptions"),
    ("refreshSubscription", page, "phone page can refresh subscriptions"),
    ("ZLTParse", page, "phone page exposes its parser for regression tests"),
    ("ZLTFlags", page, "phone page exposes its country-flag helper"),
    ("group-toggle", page, "phone page has collapsible groups"),
    ("Local VPNs", page, "phone page has a separate local category"),
    ("contextMenu", page, "phone page has a row context menu"),
    ("bindRowActions", page, "phone page rows open the context menu"),
    ("expandedVlessBody", singbox, "Mac parser decodes Shadowrocket authorities"),
    ("fingerprint", singbox, "Mac parser accepts fingerprint="),
    ("xtls-rprx-vision", singbox, "Mac parser maps Vision flow"),
    ("addSubscription", model, "Mac model can add subscriptions"),
    ("refreshSubscription", model, "Mac model can refresh subscriptions"),
    ("removeSubscription", model, "Mac model can delete subscriptions"),
    ("CountryFlag", model, "Mac rows resolve country flags"),
    ("openGroupsCSV", views, "Mac app has collapsible group state"),
    ("Local VPNs", views, "Mac app has a separate local category"),
    ("contextMenu", views, "Mac rows have right-click actions"),
    ("Menu {", views, "Mac rows have a visible actions menu"),
    ("static func info", flag_code, "country-flag helper has info(title:host:)"),
    ("NSText.paste", app, "Edit > Paste menu exists"),
    ("NSText.copy", app, "Edit > Copy menu exists"),
    ("NSText.selectAll", app, "Edit > Select All menu exists"),
]:
    check(needle in where, name)

for rel in ["ZLTApp/Tests/run.sh", "ZLTApp/Tests/main.swift",
            "ZLTApp/Tests/web_parser_test.js", "ZLTApp/Sources/CountryFlag.swift"]:
    check((ROOT / rel).is_file(), f"regression test exists: {rel}")

# Mobile UX & Google Play security invariants (future-build guard)
android_manifest = read("AndroidApp/AndroidManifest.xml")
android_main = read("AndroidApp/src/com/morad/zltx28/MainActivity.java")
android_ui = read("AndroidApp/assets/index.html")
check((ROOT / "AndroidApp/res/xml/network_security_config.xml").is_file(),
      "Android app ships scoped network_security_config.xml")
check('usesCleartextTraffic="true"' not in android_manifest,
      "AndroidManifest.xml does not allow global cleartext HTTP")
check("MIXED_CONTENT_ALWAYS_ALLOW" not in android_main,
      "MainActivity.java disallows WebView mixed content")
check("user-scalable=no" not in android_ui and "maximum-scale=1" not in android_ui,
      "Android UI does not disable pinch zoom")
for needle, label in [
    ("viewport-fit=cover", "viewport-fit=cover"),
    ("100dvh", "100dvh zero-scroll lock"),
    ("overscroll-behavior", "overscroll-behavior"),
    ("prefers-reduced-motion", "prefers-reduced-motion"),
]:
    check(needle in android_ui, f"Android UI includes {label}")

model_src = (ROOT / "ZLTApp/Sources/Model.swift").read_text(encoding="utf-8")
check("isAllowedUpdateURL" in model_src and "guard let checksumsURL, Self.isAllowedUpdateURL(checksumsURL)" in model_src,
      "ZLTApp self-updater enforces fail-closed SHA256SUMS.txt & GitHub HTTPS check")

for shell_file in ["ZLTApp/Resources/router/web/zlt.cgi", "awg/vpn"]:
    shells = ["sh"]
    if subprocess.run(["sh", "-c", "command -v dash"],
                      capture_output=True).returncode == 0:
        shells.append("dash")
    for shell in shells:
        proc = subprocess.run([shell, "-n", str(ROOT / shell_file)],
                              capture_output=True, text=True)
        check(proc.returncode == 0, f"{shell} -n {shell_file}: {proc.stderr.strip()}")

if errors:
    print("Harness drift check FAILED:")
    for error in errors:
        print(" - " + error)
    sys.exit(1)

print("Harness drift check passed: versions, web API, menu, parser, tests, shell syntax.")
