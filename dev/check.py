#!/usr/bin/env python3
"""Runs every check of this repository, several at the same time: python3 dev/check.py

  --list            say what there is, and run nothing
  --only story      only checks with this in their name
  --quick           leave out the slow ones (marked in the list)
  --part 2/4        the second of four parts, for GitHub
  --jobs 2          how many at the same time (default: one for each core, at most 6)
  --logs folder     keep what each check printed

It needs Python 3 and Godot 4.7.1, as "godot" or in the variable GODOT. Each check gets a user folder of its own, so
nothing reaches the real game's. The exit code is 0 only if everything passed. A mistake inside a script counts, even if
the check itself says that all is well. Nothing here says how the mod behaves in the real game."""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
MOD = HOME / "scenario_box"
GODOT = os.environ.get("GODOT") or shutil.which("godot") or "godot"
WRONG = re.compile(r"SCRIPT ERROR|Parse Error|Failed to load script|SHADER ERROR|[Ss]hader compilation failed")
MAY_BE_IN_THE_MOD = {".gd", ".json", ".md", ".ogg", ".mp3", ".wav", ".qoa", ".png"}
LIMIT = 900        # seconds for one check
ALONE = "speed"    # checks that measure time run alone, at the end


class Check:
    def __init__(self, name, command=None, seconds=5, window=False, does=None):
        self.name, self.command, self.seconds, self.window, self.does = name, command, seconds, window, does


def godot(*rest, headless=True):
    return [GODOT, *(["--headless", "--no-header"] if headless else []), "--path", str(HOME), *rest]


def script(file, *rest):
    return godot("--script", file, *(["--", *rest] if rest else []))


def every_check():
    """Seconds are what it took on a cloud server in December 2026. They only decide the order and the parts."""
    out = [Check("files", does=files), Check("generated pages", does=generated)]
    slow = {"map": 55, "script": 23, "words": 23, "library": 23}
    for path in sorted((HOME / "dev/tests").glob("*.gd")):
        name, at = path.stem, path.relative_to(HOME).as_posix()
        if name == "story":
            out += [Check("story", script(at, "-damaged"), 40), Check("story, damaged files", script(at, "damaged"), 170)]
        elif name == "windows":
            out += [Check(name, script(at, "test_")), Check("windows, over the way", script(at, "test_", "real")), Check("windows, every mission", script(at, "missions"), 90)]
        elif name != "pace":
            out.append(Check(name.replace("_", " "), script(at), slow.get(name, 7)))
    for pack in sorted(p.parent for p in HOME.rglob("pack.json") if "build" not in p.relative_to(HOME).parts):
        at = pack.relative_to(HOME).as_posix()
        out.append(Check(f"pack {pack.name}", script("scenario_box/box.gd", "check", at), 1))
        if any((pack / "dry").glob("*.json")):
            out.append(Check(f"dry runs of {pack.name}", script("scenario_box/box.gd", "dry", at), 2))
    for name, folder, rest, seconds in (("screens", "screens", [], 90), ("screens together", "screens", ["together.tscn"], 90), ("screens skirmish", "screens", ["skirmish.tscn"], 5), ("screens, our missions", "screens", ["shipped.tscn"], 60), ("editor, first half", "editor", ["--", "--only=first_half"], 200), ("editor, second half", "editor", ["--", "--only=second_half"], 200), ("editor, sounds", "editor", ["--", "--only=with_sounds"], 150), ("editor, missions of their own", "editor", ["--", "--only=own_missions"], 200), ("editor, more missions", "editor", ["--", "--only=more_missions"], 200), ("editor, long words", "editor", ["--", "--long", "--only=pages_fit"], 40)):
        out.append(Check(name, [GODOT, "--path", str(HOME / "dev" / folder), *rest], seconds, window=True))
    # The hardest case: a small window, large text, strong contrast, and words 40% longer than the English ones.
    hard = ["--resolution", "1280x720", "--", "--long", "--text=150", "--contrast", "--calm"]
    for name, scene, seconds in (("screens, large and long", [], 90), ("screens together, large and long", ["together.tscn"], 90), ("screens, our missions, large and long", ["shipped.tscn"], 60)):
        out.append(Check(name, [GODOT, "--path", str(HOME / "dev/screens"), *scene, *hard], seconds, window=True))
    # In parts, because all of it at once came close to its 300 seconds on GitHub's computers. None is quick.
    for name, part, seconds in (("world editor window", "rest", 130), ("world editor, side by side", "beside", 75), ("world editor, from the manager", "manager", 15), ("world editor, small and large maps", "sizes", 45)):
        out.append(Check(name, [sys.executable, str(HOME / "dev/world_editor.py"), f"--only={part}"], seconds, window=True))
    out.append(Check("download", [sys.executable, str(HOME / "pack.py"), "--try"], 5))
    return out


# --- Checks without Godot --------------------------------------------------------------------------

def files():
    """What is in the repository, and above all in the folder that players get."""
    bad = []
    for path in HOME.rglob("*.json"):
        if ".git" not in path.parts and "build" not in path.relative_to(HOME).parts:
            try:
                json.loads(path.read_text("utf-8"))
            except ValueError as why:
                bad.append(f"{path.relative_to(HOME)}: {why}")
    if (HOME / "LICENSE").read_bytes() != (MOD / "LICENSE").read_bytes():
        bad.append("LICENSE and scenario_box/LICENSE differ.")
    about = json.loads((MOD / "mod.json").read_text("utf-8"))
    if about.get("id") != MOD.name:
        bad.append("The id in mod.json has to match the name of the mod's folder.")
    for path in sorted(p for p in MOD.rglob("*") if p.is_file()):
        at = path.relative_to(HOME).as_posix()
        if path.suffix not in MAY_BE_IN_THE_MOD and path.name != "LICENSE":
            bad.append(f"{at}: this kind of file doesn't belong into the mod.")
        if path.suffix != ".gd":
            continue
        for number, line in enumerate(path.read_text("utf-8").splitlines(), 1):
            code = line.split("#")[0]
            # DefiladeSE compiles our scripts from text, so one can't name another.
            if re.match(r"\s*class_name\s", code) or re.search(r"\bpreload\(", code):
                bad.append(f"{at}:{number}: no class_name and no preload in the mod.")
            # In the released game, `x is Node` with a deleted x silently ends the whole function.
            if re.search(r"(?<![\w.])([\w.]+) is (?:not )?\w+\b.*\bis_instance_valid\(\1\)", code):
                bad.append(f"{at}:{number}: is_instance_valid has to come before `is`.")
            if re.search(r"\bOS\.(execute|create_process|create_instance|shell_open|shell_show_in_file_manager)\b", code):
                bad.append(f"{at}:{number}: the mod never starts a program or opens a file or link.")
    return bad


def generated():
    bad = []
    for tool in ("words_page.py", "assistant_guide.py"):
        did = subprocess.run([sys.executable, str(HOME / "dev" / tool), "--check"], capture_output=True, text=True, encoding="utf-8")
        if did.returncode:
            bad.append(f"Run python3 dev/{tool}. {(did.stdout + did.stderr).strip()[-600:]}")
    return bad


# --- Running ---------------------------------------------------------------------------------------

def run(check):
    """(passed, seconds, what it printed)"""
    start = time.monotonic()
    if check.does:
        bad = check.does()
        return not bad, time.monotonic() - start, "\n".join(bad)
    command = list(check.command)
    if check.window and sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
        command = ["xvfb-run", "-a", *command]
    with tempfile.TemporaryDirectory(prefix="scenario-box-check-", ignore_cleanup_errors=True) as user:
        env = {**os.environ, "XDG_DATA_HOME": user, "XDG_CACHE_HOME": user, "APPDATA": user, "PYTHONUTF8": "1"}
        try:
            did = subprocess.run(command, env=env, cwd=HOME, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=LIMIT)
            said, code = did.stdout.decode("utf-8", "replace"), did.returncode
        except subprocess.TimeoutExpired as late:
            said, code = (late.stdout or b"").decode("utf-8", "replace") + f"\nStopped after {LIMIT} seconds.", 1
        except OSError as why:
            said, code = f"It couldn't start {command[0]}: {why}", 1
    return code == 0 and not WRONG.search(said), time.monotonic() - start, said


def what_matters(said):
    lines = said.splitlines()
    bad = [i for i, line in enumerate(lines) if WRONG.search(line) or re.search(r"\bFAIL|^error|Traceback|Stopped after", line)]
    show = sorted({j for i in bad[:20] for j in range(i, min(i + 3, len(lines)))}) or range(max(0, len(lines) - 15), len(lines))
    return "\n".join("      " + lines[i][:300] for i in show)


def share(checks, part, of):
    """The slowest first, each to whoever has the least so far."""
    parts = [[0, []] for _ in range(of)]
    for check in checks:
        least = min(parts, key=lambda p: p[0])
        least[0] += check.seconds
        least[1].append(check)
    return parts[part - 1][1]


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--list", action="store_true")
    ask.add_argument("--only", default="")
    ask.add_argument("--quick", action="store_true")
    ask.add_argument("--part", default="1/1")
    ask.add_argument("--jobs", type=int, default=min(os.cpu_count() or 2, 6))
    ask.add_argument("--logs", type=Path)
    a = ask.parse_args()
    checks = [c for c in every_check() if a.only.lower() in c.name.lower() and not (a.quick and c.seconds > 60)]
    checks.sort(key=lambda c: -c.seconds)
    part, of = (int(n) for n in a.part.split("/"))
    checks = share(checks, part, of)
    if a.list:
        for c in checks:
            print(f"{c.name}{'   (slow)' if c.seconds > 60 else ''}")
        return 0
    if not checks:
        print("There is no such check. --list says what there is.")
        return 2
    if a.logs:
        a.logs.mkdir(parents=True, exist_ok=True)
    failed = []

    def one(check):
        good, seconds, said = run(check)
        if a.logs:
            (a.logs / (re.sub(r"\W+", "-", check.name) + ".txt")).write_text(said, "utf-8")
        print(f"{'ok  ' if good else 'FAIL'}  {check.name}  ({seconds:.0f} s)" + ("" if good else "\n" + what_matters(said)), flush=True)
        if not good:
            failed.append(check.name)

    with ThreadPoolExecutor(max(1, a.jobs)) as side_by_side:
        list(side_by_side.map(one, [c for c in checks if ALONE not in c.name]))
    for check in checks:
        if ALONE in check.name:
            one(check)
    print(f"\nAll {len(checks)} passed." if not failed else f"\n{len(failed)} of {len(checks)} failed: {', '.join(failed)}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
