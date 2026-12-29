"""Run every game/tests/test_*.gd headless and report. Needs Python 3 and Godot 4.8."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4"))
    parser.add_argument("only", nargs="*", help="Parts of test names to run")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Pass --godot /path/to/godot or set GODOT")
    run = lambda extra, wait: subprocess.run([args.godot, "--headless", "--path", str(GAME), *extra], stdout=subprocess.PIPE,
                                             stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace", timeout=wait)
    run(["--import"], 900)
    failed = 0
    tests = sorted(p.name for p in (GAME / "tests").glob("test_*.gd"))
    tests = [t for t in tests if not args.only or any(o in t for o in args.only)]
    for name in tests:
        try:
            result = run(["--script", f"res://tests/{name}"], 180)
            out, code = result.stdout, result.returncode
        except subprocess.TimeoutExpired as late:
            out, code = str(late.stdout or "") + "\nTimed out", 1
        good = code == 0 and "\nOK " in "\n" + out and "ERROR:" not in out and "SCRIPT ERROR" not in out
        failed += not good
        print(("pass  " if good else "FAIL  ") + name)
        if not good:
            print("\n".join("      " + line for line in out.splitlines()[-40:]))
    print(f"{len(tests) - failed} of {len(tests)} passed")
    return 1 if failed or not tests else 0


if __name__ == "__main__":
    sys.exit(main())
