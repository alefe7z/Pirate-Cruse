#!/usr/bin/env bash
# Regenerate all .glb models with Blender. Uses `blender` if installed, otherwise Python + bpy.
set -euo pipefail
cd "$(dirname "$0")/.."
if command -v blender >/dev/null 2>&1; then
  blender --background --python tools/blender/generate_assets.py -- "$@"
else
  python3 tools/blender/generate_assets.py -- "$@"
fi
