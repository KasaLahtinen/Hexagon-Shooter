#!/usr/bin/env python3
"""Strip editor-only _mcp_game_helper autoload and godot_ai plugin from a project.godot file."""

import sys
from pathlib import Path


def strip_dev_plugins(project_path: Path) -> None:
    lines = project_path.read_text(encoding="utf-8").splitlines(keepends=True)
    out: list[str] = []
    skip_editor_plugins = False
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("_mcp_game_helper="):
            continue
        if stripped == "[editor_plugins]":
            skip_editor_plugins = True
            continue
        if skip_editor_plugins:
            if stripped.startswith("["):
                skip_editor_plugins = False
            elif stripped.startswith("enabled=") or stripped == "":
                continue
        out.append(line)
    project_path.write_text("".join(out), encoding="utf-8")


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <path/to/project.godot>", file=sys.stderr)
        return 2
    strip_dev_plugins(Path(sys.argv[1]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
