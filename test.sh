#!/bin/bash
# Needs macOS (system fonts) and ./build.sh first. Never touches Bluetooth or your real sessions.
set -euo pipefail
cd "$(dirname "$0")"
PY="${PYTHON:-/usr/bin/python3}"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $1"; exit 1; }

"$PY" kadranlar/test_derle.py

# every state renders and stays small enough for a quick update
for d in hazir calisiyor bekliyor bitti dustu yayin; do
  "$PY" kadranlar/terminal.py "$d" desk-watch "some status" "started 14:07" "$T/$d.bin"
  n="$(wc -c < "$T/$d.bin")"
  if [ "$n" -le 100 ] || [ "$n" -ge 20000 ]; then fail "$d face is $n bytes"; fi
done

# dry run with made-up sessions: "waiting" must win over "working"
mkdir -p "$T/caps/sessions" "$T/kayit/p" "$T/ayar"
echo '{"cwd":"/tmp/my-website"}' > "$T/kayit/p/a.jsonl"
echo '{"cwd":"/tmp/desk-watch"}' > "$T/kayit/p/b.jsonl"
printf waiting > "$T/caps/sessions/a"
printf working > "$T/caps/sessions/b"
CAPS_ISIK_DIR="$T/caps" SAAT_KAYIT_DIR="$T/kayit" SAAT_AYAR_DIR="$T/ayar" \
  ./araclar/saat-masa.app/Contents/MacOS/saat-masa --kuru 12 > "$T/log"
grep -q "NEEDS YOU" "$T/log" || { cat "$T/log"; fail "waiting session not shown"; }
grep -q "my-website" "$T/log" || { cat "$T/log"; fail "project name not shown"; }
grep -q "my-website, needs you (" "$T/log" || { cat "$T/log"; fail "face not rendered"; }
echo "all tests passed"
