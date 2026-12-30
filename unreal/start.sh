#!/bin/sh
# Starts the editor with this project, or restarts it, and loads the whole valley. Unsaved changes stop the restart.
cd "$(dirname "$0")/.." || exit 1
if tasklist | grep -q UnrealEditor.exe; then
  python unreal/call.py EditorToolset.EditorAppToolset/ExitEditor '{"bDiscardUnsavedChanges": false}' || exit 1
  for i in $(seq 1 30); do tasklist | grep -q UnrealEditor.exe || break; sleep 1; done
fi
"/c/Program Files/Epic Games/UE_5.9/Engine/Binaries/Win64/UnrealEditor.exe" "$(cygpath -m "$PWD")/VanaraRising.uproject" >/dev/null 2>&1 &
for i in $(seq 1 90); do sleep 1; netstat -ano | grep -q "127.0.0.1:8000 .*LISTENING" && break; done
for i in $(seq 1 30); do                       # busy at first: asks again until the valley is loaded
  sleep 4
  python unreal/call.py unreal/load.py 2>&1 | grep returnValue && break
done
for flag in Splines BillboardSprites SelectionOutline Grid; do      # the editor's own lines and icons, back at every start
  python unreal/call.py EditorToolset.EditorAppToolset/SetShowFlag "{\"flagName\": \"$flag\", \"bEnabled\": false}" >/dev/null
done
