"""Test the actual Swift-embedded deployment shell against temporary files only."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / "ZLTApp/Sources/Model.swift").read_text()
start = source.index('let done = await RouterSSH.run("""', source.index("static func installWebAppFiles"))
payload = source[start:].split('"""', 2)[1]
with tempfile.TemporaryDirectory() as work:
    for failure in ("none", "write", "syntax", "uninstalled", "old-engine"):
        scratch = Path(work) / failure
        scratch.mkdir()
        upload = scratch / "staged"
        upload.mkdir()
        dest = scratch / "dest"
        dest.mkdir()
        targets = [dest / x for x in ("vpn", "keepalive", "page", "cgi")]
        for n, target in enumerate(targets):
            script = "#!/bin/sh\n# new\n"
            if n == 0:
                script += "echo " + ("6" if failure == "old-engine" else "7") + "\n"
            (upload / str(n)).write_text(script)
            target.write_text("old\n")
        removed = scratch / "engine-uninstalled"
        if failure == "uninstalled":
            removed.touch()
        if failure == "syntax":
            (upload / "3").write_text("if\n")
        commands = "\n".join(f"put {i} '{p}' 755" for i, p in enumerate(targets))
        shell = "flock() { :; }\n" + (payload.replace(r"\(stage)", str(upload))
                 .replace(r"\(installs)", commands)
                 .replace("/data/zltx28/engine-uninstalled", str(removed))
                 .replace("mkdir -p /tzwww/cgi-bin", ":"))
        if failure == "write":
            shell = f"""mv() {{
              case "$*" in *'{targets[2]}.staged.new '*) return 1 ;; esac
              command mv "$@"
            }}
            """ + shell
        r = subprocess.run(["/bin/sh", "-c", shell], capture_output=True, text=True)
        if failure == "none":
            assert r.returncode == 0 and "WEB_OK" in r.stdout, r.stderr
            assert all("new" in p.read_text() for p in targets)
        else:
            assert r.returncode != 0 and "WEB_OK" not in r.stdout, r.stderr
            assert all(p.read_text() == "old\n" for p in targets), (failure, r.stderr)
        assert not upload.exists(), failure
print("Four-file router deploy tests passed: install, rollback, script validation, version mismatch and uninstall interlock.")
