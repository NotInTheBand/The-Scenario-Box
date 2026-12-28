#!/usr/bin/env python3
"""Makes the downloads in build/: the mod, and the Claude helper beside it. python3 pack.py

It needs only Python 3 and publishes nothing. The same files always give the same zip, byte for byte, so anybody can
check that a download was made from this repository. With --try it makes them in a temporary folder, unpacks the mod
again and lets Godot load every script, without leaving anything behind."""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

HOME = Path(__file__).resolve().parent
MOD = HOME / "scenario_box"
NOT_FOR_PLAYERS = {"README.md", "examples/README.md", "sounds/README.md"}      # all are for people who work on the mod
KINDS = {".gd", ".json", ".md", ".ogg", ".mp3", ".wav", ".qoa", ".png"}

sys.path.insert(0, str(HOME / "claude_helper"))
import pack as helper  # noqa: E402  claude_helper/pack.py


def the_mod():
    """What players get: {name in the zip: bytes}."""
    if (HOME / "LICENSE").read_bytes() != (MOD / "LICENSE").read_bytes():
        sys.exit("LICENSE and scenario_box/LICENSE differ.")
    about = json.loads((MOD / "mod.json").read_text("utf-8"))
    if about["id"] != MOD.name:
        sys.exit("The id in mod.json has to match the name of the mod's folder.")
    files = {}
    for path in MOD.rglob("*"):
        name = path.relative_to(MOD).as_posix()
        if path.is_symlink():
            sys.exit(f"{name} is a link. Links don't belong into the mod.")
        if not path.is_file() or name in NOT_FOR_PLAYERS:
            continue
        if path.suffix not in KINDS and name != "LICENSE":
            sys.exit(f"{name} doesn't belong into the mod.")
        files[f"{MOD.name}/{name}"] = path.read_bytes()
    text = (HOME / "README-players.txt").read_text("utf-8")
    if about["version"] not in text:
        sys.exit(f"README-players.txt doesn't name the version {about['version']}.")
    files[f"{MOD.name}/README.txt"] = text.replace("\n", "\r\n").encode()
    return about["version"], files


def make(build):
    build.mkdir(parents=True, exist_ok=True)
    version, files = the_mod()
    mod = build / f"scenario-box-{version}.zip"
    helper.put(mod, files)
    return [mod, helper.make(build)]


def try_it(mod, folder):
    """Unpacks the zip as a player would, and lets Godot load every script and check the missions in it."""
    with zipfile.ZipFile(mod) as z:
        z.extractall(folder)
    (folder / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Unpacked Scenario Box"\n', "utf-8")
    shutil.copy(HOME / "dev/load_all.gd", folder / "load_all.gd")
    godot = os.environ.get("GODOT") or shutil.which("godot") or "godot"
    start = [godot, "--headless", "--no-header", "--path", str(folder), "--script"]
    bad = subprocess.run([*start, "load_all.gd"]).returncode
    for pack in sorted((folder / "scenario_box/examples").glob("*/pack.json")):
        bad |= subprocess.run([*start, "scenario_box/box.gd", "--", "check", str(pack.parent)]).returncode
    return bad


def main():
    if "--try" in sys.argv:
        with tempfile.TemporaryDirectory(prefix="scenario-box-download-") as place:
            first = make(Path(place) / "one")
            again = make(Path(place) / "two")
            if any(a.read_bytes() != b.read_bytes() for a, b in zip(first, again)):
                sys.exit("Making the download twice gave two different files.")
            alone = Path(place) / "alone"
            alone.mkdir()
            by_itself = "import sys, pathlib; sys.path.insert(0, sys.argv[1]); import pack; pack.make(pathlib.Path(sys.argv[2]))"
            subprocess.run([sys.executable, "-c", by_itself, str(HOME / "claude_helper"), str(alone)], check=True)
            if (alone / first[1].name).read_bytes() != first[1].read_bytes():
                sys.exit("claude_helper/pack.py by itself makes another file than this does.")
            return try_it(first[0], Path(place) / "unpacked")
    for path in make(HOME / "build"):
        print(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(HOME).as_posix()}  ({path.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
