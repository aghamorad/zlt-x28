"""Exercise real shell/CGI dispatch with private temporary state; no network."""
from pathlib import Path
import json
import os
import shlex
import subprocess
import sys
import tempfile
import time

root = Path(__file__).resolve().parents[2]
# Keep all function definitions (earlier function-local case statements exist).
base = (root / "awg/vpn").read_text().rsplit('\ncase "$1" in\n', 1)[0]
base = base.replace("exec 1000<&- 2>/dev/null", ":")
with tempfile.TemporaryDirectory() as work:
    tmp = Path(work)
    exe = tmp / "flock"
    exe.write_text(f"""#!{sys.executable}
import fcntl,sys
try: fcntl.flock(int(sys.argv[-1]), fcntl.LOCK_EX | fcntl.LOCK_NB)
except BlockingIOError: raise SystemExit(1)
""")
    exe.chmod(0o700)
    env = {**os.environ, "PATH": f"{tmp}:{os.environ['PATH']}", "TEST_DIR": work}
    wrapper = tmp / "controller"
    wrapper.write_text(base + """
POWER_LOCK="$TEST_DIR/vpn.lock"
case "$1" in
    lock) with_power_lock sh -c 'touch "$TEST_DIR/held"; while [ ! -f "$TEST_DIR/release" ]; do sleep 0.05; done' ;;
    change) with_power_lock sh -c 'echo CHANGED' ;;
esac
""")
    cmd = ["/bin/sh", str(wrapper)]
    with subprocess.Popen(cmd + ["lock"], env=env) as first:
        try:
            until = time.monotonic() + 4
            while not (tmp / "held").exists() and time.monotonic() < until:
                time.sleep(0.03)
            assert (tmp / "held").exists()
            raced = subprocess.run(cmd + ["change"], env=env, capture_output=True, text=True)
            assert raced.returncode == 75 and "CHANGED" not in raced.stdout, raced
        finally:
            (tmp / "release").touch()
        assert first.wait(4) == 0
    after = subprocess.run(cmd + ["change"], env=env, capture_output=True, text=True)
    assert after.returncode == 0 and "CHANGED" in after.stdout, after

    fake_vpn = tmp / "vpn"
    fake_vpn.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$TEST_DIR/commands"\necho controlled\n')
    fake_vpn.chmod(0o700)
    cgi=(root / "ZLTApp/Resources/router/web/zlt.cgi").read_text()
    cgi=cgi.replace("/usr/bin/vpn", shlex.quote(str(fake_vpn)))
    cgi=cgi.replace('export LC_ALL=C','export LC_ALL=C\ntimeout() { shift; "$@"; }')
    cgi=cgi.replace('TMP=/tmp/zlt-web.$$','TMP="$TEST_DIR/cgi.$$"')
    def hit(q, method="POST", intent="power", origin="http://192.168.70.1"):
        response = subprocess.run(
            ["/bin/sh", "-c", cgi],
            env={**env, "QUERY_STRING": q, "REQUEST_METHOD": method,
                 "HTTP_X_ZLT_INTENT": intent, "HTTP_ORIGIN": origin},
            capture_output=True, text=True, timeout=5)
        assert response.returncode == 0, response.stderr
        return json.loads(response.stdout.strip().splitlines()[-1])
    assert not hit("act=vpn_off", method="GET")["ok"]
    assert not hit("act=vpn_off", intent="")["ok"]
    assert not hit("act=vpn_off", origin="https://example.com")["ok"]
    assert not hit("act=vpn_on&engine=wrong")["ok"]
    assert not (tmp / "commands").exists()
    assert hit("act=vpn_on&engine=sb")["ok"]
    assert hit("act=vpn_restart&engine=active")["ok"]
    assert hit("act=vpn_off")["ok"]
    assert (tmp / "commands").read_text().splitlines() == [
        "power on sb", "power restart active", "power off active"]
print("Unified controller tests passed: competing commands, unlock, trusted local POST and input validation.")
