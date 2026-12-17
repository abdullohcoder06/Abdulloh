#!/usr/bin/env bash
# Синтаксическая проверка mt5/MrCasino_v4.mq5 через g++ и численные тесты.
# НЕ заменяет компиляцию в MetaEditor (F7): MQL5-специфичные ошибки здесь не видны.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
src="$here/../../mt5/MrCasino_v4.mq5"
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
python3 "$here/mq2cpp.py" "$src" > "$build/full.cpp"
cp "$build/full.cpp" "$build/full_noinc.cpp"
echo "== g++ -fsyntax-only (предупреждения считаются ошибками)"
g++ -std=c++17 -fsyntax-only -Wall -Wconversion -Wfloat-conversion -Wno-unused-variable -Werror -I"$here" "$build/full.cpp"
echo "OK: 0 ошибок, 0 предупреждений"
for t in test_lot_patterns test_hcs; do
  echo "== $t"
  g++ -std=c++17 -w -I"$build" -I"$here" "$here/$t.cpp" "$here/stubs_impl.cpp" -o "$build/$t"
  "$build/$t"
done
