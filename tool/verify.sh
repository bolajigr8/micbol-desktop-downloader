#!/usr/bin/env bash
# MICBOL Downloader — run every check and print a pass/fail table (adapted from MICBOL Player).
# Usage (Git Bash, from anywhere):
#   bash tool/verify.sh            # pub get, then analyze + tests at the same time
#   bash tool/verify.sh --build    # + the Windows release build
# It never stops at the first failure. Full logs: tool/.verify-logs/ (git-ignored).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOGS="$ROOT/tool/.verify-logs"
mkdir -p "$LOGS"
BUILD=0
for arg in "$@"; do
  case "$arg" in
    --build) BUILD=1 ;;
    *) echo "unknown option: $arg"; exit 2 ;;
  esac
done

ROWS=()
FAILED=0

# start <name> <command…> — runs in the project root; output in <name>.log, exit code in <name>.code
start() {
  local base="$LOGS/${1// /_}"; shift
  rm -f "$base.code"
  ( cd "$ROOT" && "$@" >"$base.log" 2>&1; echo $? >"$base.code" )
}

# report <name> — adds the row for the table
report() {
  local base="$LOGS/${1// /_}" code tests first
  code=$(cat "$base.code" 2>/dev/null || echo 1)
  tests=$(tr '\r' '\n' <"$base.log" | grep -oE '\+[0-9]+( ~[0-9]+)?: All tests passed' | tail -1 | grep -oE '^\+[0-9]+' | tr -d '+')
  if [ "$code" -eq 0 ]; then
    ROWS+=("$(printf '%-16s | PASS   | %-5s |' "$1" "${tests:--}")")
  else
    FAILED=1
    first=$(tr -d '\r' <"$base.log" | grep -m1 -iE 'error|fail|issue|exception|warning' | cut -c1-110)
    ROWS+=("$(printf '%-16s | FAIL   | %-5s | %s' "$1" "${tests:--}" "${first:-exit code $code}")")
  fi
}

echo "… pub get";            start "pub get" flutter pub get;  report "pub get"
echo "… analyze + tests"
start "analyze" flutter analyze --no-pub &
start "flutter test" flutter test --no-pub &
wait
report "analyze"; report "flutter test"
if [ $BUILD -eq 1 ]; then
  echo "… Windows build";    start "windows build" flutter build windows --release --no-pub;  report "windows build"
fi

echo
printf '%-16s | %-6s | %-5s | %s\n' "check" "result" "tests" "first error line"
printf -- '-----------------+--------+-------+------------------------\n'
printf '%s\n' "${ROWS[@]}"
echo
if [ $FAILED -eq 0 ]; then echo "ALL CHECKS PASSED"; else echo "SOME CHECKS FAILED — see tool/.verify-logs/"; fi
exit $FAILED
