"""Test the bundled uninstall worker in a temporary fake router root."""
from pathlib import Path
import os
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / "ZLTApp/Resources/router/uninstall.sh").read_text()
with tempfile.TemporaryDirectory() as work:
    for case in ("normal", "stop-fails", "unverified-file", "legacy-engine"):
        sandbox = Path(work) / case
        sandbox.mkdir()
        dirs = {key: sandbox / key.lower() for key in ("BIN", "DATA", "INIT", "WEB")}
        for folder in dirs.values():
            folder.mkdir()
        bin_, data, init, web = [dirs[k] for k in ("BIN", "DATA", "INIT", "WEB")]
        (data / "bin").mkdir()
        (data / "singbox/links").mkdir(parents=True)
        kept = data / "singbox/links/private.json"
        kept.write_text("private fixture")
        (web / "cgi-bin").mkdir()
        marker = data / "engine-uninstalled"
        commands = sandbox / "commands"
        vpn = bin_ / "vpn"
        vpn.write_text("""#!/bin/sh
# WANTED_FLAG=/data/zltx28/wanted
echo "$*" >> "$TEST_COMMANDS"
case "$*" in
    'power version') echo "$TEST_VERSION" ;;
    'power off') [ "$TEST_REFUSE_STOP" = 0 ] ;;
    'split suspend') exit 0 ;;
    *) exit 2 ;;
esac
""")
        vpn.chmod(0o755)
        (bin_ / "vpn-keepalive").write_text("# vpn-keepalive —\n")
        (init / "amneziawg").write_text("# Boot-time persistence for the AmneziaWG tunnel on the ZLT X28.\n")
        (init / "singbox").write_text("# sing-box on the ZLT X28.\n")
        (web / "cgi-bin/zlt").write_text("WEB_VERSION=6\n")
        (web / "zlt.html").write_text('<button id="switchBtn">')
        for name in ("amneziawg-go", "awgctl", "uapipush", "dotbridge", "sing-box"):
            target = data / "bin" / name
            target.write_text("engine")
            (bin_ / name).symlink_to(target)
        if case == "unverified-file":
            (init / "singbox").write_text("an unrelated vendor service")
        suffix = "BIN=/usr/bin\nDATA=/data/zltx28\nINIT=/etc/init.d\nWEB=/tzwww"
        assert suffix in source
        script = source.replace(suffix, "\n".join(f"{key}='{val}'" for key,val in dirs.items()))
        # The simulated router never signals real OS processes.
        script = script.replace("set -eu", "set -eu\npgrep() { return 1; }\nsync() { :; }", 1)
        env = {**os.environ, "TEST_COMMANDS": str(commands),
               "TEST_REFUSE_STOP": "1" if case == "stop-fails" else "0",
               "TEST_VERSION": "5" if case == "legacy-engine" else "6"}
        run = subprocess.run(["/bin/sh", "-c", script], env=env, capture_output=True, text=True)
        assert kept.read_text() == "private fixture"
        if case == "normal":
            assert run.returncode == 0 and "ZLT_UNINSTALLED" in run.stdout, run
            assert marker.exists() and not vpn.exists()
            assert not (bin_ / "sing-box").exists()
            assert not (web / "cgi-bin/zlt").exists()
            assert commands.read_text().splitlines() == ["power version", "power off", "split suspend"]
            again = subprocess.run(["/bin/sh", "-c", script], env=env, capture_output=True, text=True)
            assert again.returncode == 0 and "ZLT_UNINSTALLED" in again.stdout
        else:
            assert run.returncode != 0 and "ZLT_UNINSTALLED" not in run.stdout, (case, run)
            assert not marker.exists() and vpn.exists() and (data / "bin/sing-box").exists()
            if case == "unverified-file":
                assert not commands.exists()
print("Engine uninstall tests passed: preserve profiles, reject unknown files, refuse unsafe stop, repeat safely.")
