#!/usr/bin/env bash
# Синтаксическая проверка mt5/NewsStraddle_XAU.mq5 через g++.
# НЕ заменяет компиляцию в MetaEditor (F7): MQL5-специфичные ошибки здесь не видны.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
src="$here/../../mt5/NewsStraddle_XAU.mq5"
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
python3 "$here/mq2cpp.py" "$src" > "$build/full.cpp"
echo "== g++ -fsyntax-only (предупреждения считаются ошибками)"
g++ -std=c++17 -fsyntax-only -Wall -Wconversion -Wfloat-conversion -Wno-unused-variable -Wno-unused-parameter -Werror -I"$here" "$build/full.cpp"
echo "OK: 0 ошибок, 0 предупреждений"
