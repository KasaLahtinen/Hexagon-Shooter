#!/usr/bin/env python3
"""Toggle editor-only godot_ai MCP plugin & _mcp_game_helper autoload in local project.godot.

Tracked project.godot keeps them disabled so fresh git clones open cleanly.
Usage: python3 scripts/dev/toggle_mcp.py [on|off|status]
"""

import sys
from pathlib import Path

PROJECT_FILE = Path(__file__).resolve().parents[2] / "project.godot"
AUTOLOAD_LINE = '_mcp_game_helper="*res://addons/godot_ai/runtime/game_helper.gd"\n'
SYNTH_LINE = 'SynthEngine="*res://scripts/global/synth_engine.gd"\n'
EDITOR_PLUGINS_BLOCK = '[editor_plugins]\n\nenabled=PackedStringArray("res://addons/godot_ai/plugin.cfg")\n\n'


def is_enabled(text: str) -> bool:
    return "_mcp_game_helper=" in text or "res://addons/godot_ai/plugin.cfg" in text


def set_state(enable: bool) -> None:
    text = PROJECT_FILE.read_text(encoding="utf-8")
    # First normalize by stripping any existing MCP lines
    lines = text.splitlines(keepends=True)
    cleaned: list[str] = []
    skip_ep = False
    for line in lines:
        s = line.strip()
        if s.startswith("_mcp_game_helper="):
            continue
        if s == "[editor_plugins]":
            skip_ep = True
            continue
        if skip_ep:
            if s.startswith("["):
                skip_ep = False
            elif s.startswith("enabled=") or s == "":
                continue
        cleaned.append(line)
    base = "".join(cleaned)

    if not enable:
        PROJECT_FILE.write_text(base, encoding="utf-8")
        print("godot_ai MCP disabled in project.godot (clean for git).")
        return

    if SYNTH_LINE in base:
        base = base.replace(SYNTH_LINE, SYNTH_LINE + AUTOLOAD_LINE, 1)
    if "[global_group]" in base:
        base = base.replace("[global_group]", EDITOR_PLUGINS_BLOCK + "[global_group]", 1)
    else:
        base += "\n" + EDITOR_PLUGINS_BLOCK
    PROJECT_FILE.write_text(base, encoding="utf-8")
    print("godot_ai MCP enabled in local project.godot. Remember to run `toggle_mcp.py off` before committing!")


def main() -> int:
    cmd = sys.argv[1].lower() if len(sys.argv) > 1 else "status"
    if cmd == "status":
        state = "ON" if is_enabled(PROJECT_FILE.read_text(encoding="utf-8")) else "OFF"
        print(f"godot_ai MCP in project.godot: {state}")
        return 0
    if cmd == "on":
        set_state(True)
        return 0
    if cmd == "off":
        set_state(False)
        return 0
    print("Usage: toggle_mcp.py [on|off|status]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
