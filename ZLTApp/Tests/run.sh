#!/bin/sh
# Parser regression tests for both the Mac app (Swift) and the router page (JS).
# Run from the repository root (or anywhere):  ./ZLTApp/Tests/run.sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
mkdir -p ZLTApp/.build
BIN=ZLTApp/.build/zlt-singbox-tests
swiftc -O ZLTApp/Sources/SingBox.swift ZLTApp/Sources/CountryFlag.swift \
    ZLTApp/Tests/main.swift -o "$BIN"
"$BIN"
osascript -l JavaScript ZLTApp/Tests/web_parser_test.js \
    "$ROOT/ZLTApp/Resources/router/web/index.html"
sh -n ZLTApp/Resources/router/web/zlt.cgi
if command -v dash >/dev/null 2>&1; then
    dash -n ZLTApp/Resources/router/web/zlt.cgi
fi
sh -n awg/vpn
sh -n awg/vpn-keepalive
sh ZLTApp/Tests/power_test.sh
python3 ZLTApp/Tests/power_deploy_test.py
python3 ZLTApp/Tests/power_controller_test.py
python3 ZLTApp/Tests/uninstall_test.py
sh -n ZLTApp/Resources/router/install.sh
sh -n ZLTApp/Resources/router/uninstall.sh
echo "Parser and shell checks passed."
