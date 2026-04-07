#!/usr/bin/env sh
set -eu

if ! command -v godot >/dev/null 2>&1; then
  echo "godot executable not found on PATH"
  exit 1
fi

if [ ! -f "project.godot" ]; then
  echo "project.godot not found"
  exit 1
fi

mkdir -p ".factory/library" ".factory/skills"

echo "Factory init complete for Godot gameplay mission."
