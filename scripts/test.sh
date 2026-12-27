#!/bin/bash
# Runs every check. Independent parts run at the same time, except on a computer with few processor cores.
set -uo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
logs=$(mktemp -d); trap 'rm -rf "$logs"' EXIT
names=(); pids=(); cores=$(sysctl -n hw.ncpu)
start() { local name="$1"; shift; "$@" >"$logs/$name" 2>&1 & names+=("$name"); pids+=($!); [ "$cores" -ge 6 ] || wait $!; }
# One module after the other. Older versions of Xcode would run all of them in one process, where they slow each other down.
# Optimized like a release, because some tests look at how long the checks for sensitive data take.
unit() {
  local options=(-c release -Xswiftc -enable-testing -Xswiftc -warnings-as-errors)
  cd Modules && swift build --build-tests "${options[@]}" || return 1
  local module failed=0
  for module in Tests/*/; do
    swift test --skip-build --disable-xctest "${options[@]}" --filter "^$(basename "$module")\\." || failed=1
  done
  return $failed
}
# A copy with its own identifier, signed ad-hoc like a release, so it never meets the data or permissions of the real app.
self_check() {
  local app work="$PWD/.build/self-check" id executable; app=$(scripts/build.sh Debug | tail -1) && [ -d "$app" ] || return 1
  id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist").self-check"
  executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$app/Contents/Info.plist")
  rm -rf "$work"; mkdir -p "$work"; ditto "$app" "$work/Check.app"; app="$work/Check.app"
  local xpc="$app/Contents/XPCServices/ParserService.xpc"
  plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "$id.parser" "$xpc/Contents/Info.plist"
  codesign --force --sign - --options runtime --identifier "$id.parser" --entitlements Config/Service.entitlements "$xpc" || return 1
  codesign --force --sign - --options runtime --identifier "$id" --entitlements Config/App.entitlements "$app" || return 1
  "$app/Contents/MacOS/$executable" --self-check >"$logs/events-self-check.jsonl" & local pid=$!
  ( sleep 300; kill "$pid" 2>/dev/null ) >/dev/null 2>&1 & local guard=$!
  wait "$pid"; local status=$?
  pkill -P "$guard" 2>/dev/null; kill "$guard" 2>/dev/null
  cat "$logs/events-self-check.jsonl"
  [ $status -eq 0 ] || return $status
  # The trace tool must show the whole run, including the step that happened inside the service.
  local trace; trace=$(sed -n 's/.*"check.completed".*"traceId":"\([0-9a-f]*\)".*/\1/p' "$logs/events-self-check.jsonl")
  LOG_DIR="$logs" scripts/trace.sh "$trace" >"$logs/trace.txt" || return 1
  cat "$logs/trace.txt"
  grep -E 'service.check +ok .*Service.Parser' "$logs/trace.txt" && grep -E 'check.completed' "$logs/trace.txt" \
    && ! grep -E '4111|made-up|example\.com' "$logs/events-self-check.jsonl"
}
release() {
  local app; app=$(scripts/build.sh Release | tail -1) && [ -d "$app" ] || return 1
  scripts/verify-bundle.sh "$app" && scripts/test-verify-bundle.sh "$app"
}
start source scripts/lint.sh
start brand scripts/check-brand.sh
start unit unit
start release release
start self-check self_check
status=0
for index in "${!pids[@]}"; do
  if wait "${pids[$index]}"; then echo "PASS ${names[$index]}"
  else echo "FAIL ${names[$index]}"; grep -aE -A3 'recorded an issue' "$logs/${names[$index]}"; tail -60 "$logs/${names[$index]}"; status=1; fi
done
grep -hE 'Test run with' "$logs/unit"
exit $status
