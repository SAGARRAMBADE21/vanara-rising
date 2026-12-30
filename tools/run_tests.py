"""Run every game/tests/test_*.gd headless and report. Needs Python 3 and Godot 4.8."""
import argparse
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"
# Only simulations driven by physics ticks. Multi-rate checks and real-time timers
# (including save and UI tests) must keep their own clocks.
TICK_TESTS = {
    "test_combat_combatant.gd", "test_enemy_boulder.gd", "test_enemy_spawner.gd",
    "test_enemy_spawner_quests.gd", "test_player_move.gd", "test_player_climb.gd",
    "test_player_camera.gd", "test_player_control.gd",
}


def run_process(command: list[str], seconds: float) -> tuple[int, str]:
    # The console launcher and some tests spawn another Godot with our output pipe.
    # Killing just the launcher can leave communicate() waiting for that pipe forever.
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          text=True, encoding="utf-8", errors="replace",
                          start_new_session=os.name != "nt") as process:
        try:
            out, _ = process.communicate(timeout=seconds)
        except subprocess.TimeoutExpired:
            if os.name == "nt":
                subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                               stdout=subprocess.DEVNULL, check=False)
            else:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            process.kill()
            out, _ = process.communicate(timeout=10)
            return 1, out + f"\nTimed out after {seconds}s"
        return process.returncode, out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4"))
    parser.add_argument("--fixed-physics", action="store_true",
                        help="Use fixed 60 Hz for tick-based tests. Frame-rate and wall-clock tests keep real time.")
    parser.add_argument("only", nargs="*", help="Parts of test names to run")
    args = parser.parse_args()
    if not args.godot:
        parser.error("Pass --godot /path/to/godot or set GODOT")
    godot = [args.godot, "--headless", "--path", str(GAME)]
    code, out = run_process([*godot, "--import"], 900)
    if code or "ERROR:" in out or "SCRIPT ERROR" in out:
        print("FAIL  import")
        print(out)
        return 1
    failed = 0
    tests = sorted(p.name for p in (GAME / "tests").glob("test_*.gd"))
    tests = [t for t in tests if not args.only or any(o in t for o in args.only)]
    for name in tests:
        command = [*godot, "--script", f"res://tests/{name}"]
        if args.fixed_physics and name in TICK_TESTS:
            command.extend(["--fixed-fps", "60"])
        code, out = run_process(command, 180)
        good = code == 0 and "\nOK " in "\n" + out and "ERROR:" not in out and "SCRIPT ERROR" not in out
        failed += not good
        print(("pass  " if good else "FAIL  ") + name)
        if not good:
            print("\n".join("      " + line for line in out.splitlines()[-40:]))
    print(f"{len(tests) - failed} of {len(tests)} passed")
    return 1 if failed or not tests else 0


if __name__ == "__main__":
    sys.exit(main())
