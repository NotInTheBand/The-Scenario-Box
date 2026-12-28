#!/usr/bin/env python3
"""Tries the World Editor with a made-up Defilade in a temporary folder: python3 dev/world_editor.py [folder for pictures]

With --only=beside at the end it tries only the flat map beside the 3D view, with --only=music only music from the maker's PC, with --only=sizes the narrowest and the widest map,
with --only=rest everything but the first and the last of these.

It needs a screen (or xvfb-run -a in front) and Godot 4.7.1, as "godot" or in the variable GODOT."""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HOME = Path(__file__).resolve().parent.parent
GODOT = os.environ.get("GODOT") or shutil.which("godot") or "godot"
PLACES = {
    "win32": "Godot/app_userdata/Defilade",
    "darwin": "Library/Application Support/Godot/app_userdata/Defilade",
}
PROTON = ".local/share/Steam/steamapps/compatdata/5246700/pfx/drive_c/users/steamuser/AppData/Roaming/Godot/app_userdata/Defilade"


def main() -> int:
    # The pictures of the page "How to" that lies in the download: python3 dev/world_editor.py --how-to
    how_to = sys.argv[1:] == ["--how-to"]
    if how_to:
        sys.argv[1:] = [str(HOME / "world_editor/how_to")]
    only = [sys.argv.pop()] if sys.argv[-1].startswith("--only=") else []
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        at = Path(folder)
        (at / "home" / PLACES.get(sys.platform, PROTON)).mkdir(parents=True)
        # A mission from before the game was there, with something in it that isn't data.
        old = at / "own/scenario_box/mine/old_one"
        shutil.copytree(HOME / "world_editor/example", old)
        (old / "main.gd").write_text("extends Node\n", "utf-8")
        pictures = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else at / "pictures"
        return subprocess.run([GODOT, "--no-header", "--audio-driver", "Dummy", "--resolution", "1600x900", "--path", str(HOME / "world_editor"), "--",
                               f"--box={(HOME / 'scenario_box').as_posix()}", f"--home={(at / 'home').as_posix()}", f"--own={(at / 'own').as_posix()}",
                               f"--try={pictures.as_posix()}", *(["--how-to"] if how_to else []), *only], timeout=300).returncode


if __name__ == "__main__":
    sys.exit(main())
