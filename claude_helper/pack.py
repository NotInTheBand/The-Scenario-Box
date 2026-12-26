"""Makes the download of the Claude helper: build/scenario-box-claude-helper-<version>.zip. Needs only Python 3.

`pack.py` in the folder above makes this one and the mod together."""
import json
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
TOOLS = ROOT / "scenario_box/assistant/tools.json"
BATTLE = ROOT / "scenario_box/assistant/battle_tools.json"
WHEN = (2026, 1, 1, 0, 0, 0)      # the same in every zip


def manifest(tools: dict, battle: dict) -> dict:
    return {
        "manifest_version": "0.3",
        "name": "scenario-box",
        "display_name": "The Scenario Box",
        "version": tools["version"],
        "description": "Lets Claude work on the mission that is open in The Scenario Box's editor, and command in a running battle.",
        "author": {"name": "The Scenario Box"},
        "license": "GPL-3.0-only",
        "server": {
            "type": "node",
            "entry_point": "server.js",
            "mcp_config": {"command": "node", "args": ["${__dirname}/server.js"]},
        },
        "tools": [{"name": t["name"], "description": t["title"]} for t in tools["tools"] + battle["tools"]],
        "compatibility": {"platforms": ["win32", "darwin", "linux"], "runtimes": {"node": ">=18.0.0"}},
    }


def put(to: Path, files: dict) -> None:
    """The same files always give the same zip. The other downloads are packed with this, too."""
    with zipfile.ZipFile(to, "w") as z:
        for name in sorted(files):
            about = zipfile.ZipInfo(name, WHEN)
            about.compress_type = zipfile.ZIP_DEFLATED
            about.create_system = 3
            about.external_attr = 0o644 << 16
            z.writestr(about, files[name])


def make(build: Path) -> Path:
    tools = json.loads(TOOLS.read_text(encoding="utf-8"))
    battle = json.loads(BATTLE.read_text(encoding="utf-8"))
    build.mkdir(exist_ok=True)
    program = (HERE / "server.js").read_bytes()
    licence = (ROOT / "LICENSE").read_bytes()
    extension = build / "scenario-box.mcpb"
    put(extension, {
        "manifest.json": json.dumps(manifest(tools, battle), indent=2),
        "server.js": program,
        "tools.json": TOOLS.read_bytes(),
        "battle_tools.json": BATTLE.read_bytes(),
        "LICENSE": licence,
    })
    download = build / f"scenario-box-claude-helper-{tools['version']}.zip"
    put(download, {
        "scenario-box.mcpb": extension.read_bytes(),
        "server.js": program,
        "tools.json": TOOLS.read_bytes(),
        "battle_tools.json": BATTLE.read_bytes(),
        "README.txt": (HERE / "README.txt").read_bytes(),
        "LICENSE.txt": licence,
    })
    return download


if __name__ == "__main__":
    print(make(ROOT / "build"))
