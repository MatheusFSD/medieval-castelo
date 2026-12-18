#!/bin/bash
set -e
cd /c/Users/Matheus/godot_build
PY3=/c/Users/Matheus/AppData/Local/Programs/Python/Python311/python3.exe
[ -d venv ] || "$PY3" -m venv venv
export PATH="/c/Users/Matheus/godot_build/venv/Scripts:$PATH"
python --version
python -m pip install --quiet scons
python -m SCons --version | head -2
[ -d emsdk ] || git clone --depth 1 https://github.com/emscripten-core/emsdk.git
cd emsdk
./emsdk.bat install 4.0.11
./emsdk.bat activate 4.0.11
echo FERRAMENTAS_OK
