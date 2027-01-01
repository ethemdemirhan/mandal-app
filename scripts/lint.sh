#!/bin/bash
# Source rules from CONTRIBUTING.md that the compiler does not enforce.
set -uo pipefail
cd "$(dirname "$0")/.."
failures=0
deny() { # description, regex, paths...
  local description="$1" pattern="$2" hits; shift 2
  hits=$(grep -rnE --include='*.swift' "$pattern" "$@" | grep -vE '^[^:]+:[0-9]+: *//')
  [ -z "$hits" ] || { echo "FAIL: $description"; echo "$hits"; failures=$((failures + 1)); }
}
code=(App Service Modules/Sources)
deny "print and NSLog are forbidden" '(^|[^A-Za-z_.])(print|debugPrint|dump|NSLog)\(' "${code[@]}"
deny "try! and as! are forbidden" '(try|as)!' "${code[@]}"
# In a POSIX bracket expression "]" must come first, a backslash does not escape it. The samples prove that the rule works.
unwrap='[]A-Za-z0-9_)]!([].,;:)}[ ]|$)'
[ "$(printf '%s\n' 'b = c!' 'a[0]!.x' 'f()!' 'h![0]' 'if !x { }' 'j != k' | grep -cE "$unwrap")" = 4 ] \
  || { echo "FAIL: the rule for force unwraps does not work"; failures=$((failures + 1)); }
deny "force unwrap is forbidden" "$unwrap" "${code[@]}"
deny "empty catch is forbidden" 'catch[^{]*\{ *\}' "${code[@]}"
deny "try? hides a failure" 'try\?' "${code[@]}"
deny "launching processes is forbidden" '(^|[^A-Za-z])(Process\(|NSTask|posix_spawn|system\(|popen\()' "${code[@]}"
deny "networking is forbidden" 'URLSession|import Network|NWConnection|CFNetwork|WKWebView|import WebKit' "${code[@]}"
deny "only Observability may use system logging" 'Logger\(|os_log|OSLog' App Service Modules/Sources/{Capture,Core,FileSecurity,Localization,Markup,Parsers,PeerTrust,Search,ServiceBridge,Shelves,Storage}
deny "raw error text must not be used" 'localizedDescription' "${code[@]}"
deny "unsafe pointers belong in FileSecurity and Storage/Database.swift" 'withUnsafe|Unsafe[A-Z]' App Service Modules/Sources/{Capture,Core,Localization,Markup,Observability,Parsers,PeerTrust,Search,ServiceBridge,Shelves}
if grep -lE 'withUnsafe|Unsafe[A-Z]' Modules/Sources/Storage/*.swift | grep -v /Database.swift; then
  echo "FAIL: only Database.swift may use unsafe pointers in Storage"; failures=$((failures + 1)); fi
deny "the service must not open the archive" 'import (FileSecurity|Storage)' Service Modules/Sources/{Core,Observability,Parsers,PeerTrust,ServiceBridge}
deny "only the service may parse foreign content" 'import Parsers|import Vision|NSAttributedString\((data|rtf|html)|NSImage\(data|CGImageSource' App Modules/Sources/{Capture,Core,FileSecurity,Localization,Markup,Observability,PeerTrust,Search,ServiceBridge,Shelves,Storage}
deny "tests must not touch the real clipboard or keychain" 'NSPasteboard\.general|KeychainStore\(' Modules/Tests
deny "tests must not be disabled" '\.disabled\(|XCTSkip|withKnownIssue' Modules/Tests

# Third-party code needs approval first.
if grep -q '\.package(' Modules/Package.swift || grep -rq 'XCRemoteSwiftPackageReference' PegLine.xcodeproj || [ -e Modules/Package.resolved ]; then
  echo "FAIL: third-party dependency found"; failures=$((failures + 1)); fi
# There is no CI now. If it returns, every action must be pinned to a full commit SHA.
if [ -d .github/workflows ] && grep -rhE '^ *(- )?uses:' .github/workflows | grep -vE '@[0-9a-f]{40}( |$)'; then
  echo "FAIL: CI action is not pinned"; failures=$((failures + 1)); fi
# Secrets, in tracked and new files.
if git ls-files -co --exclude-standard -z | xargs -0 grep -nIE \
  'BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36}|xox[baprs]-[A-Za-z0-9-]{10,}|(password|secret|api_?key) *[=:] *"[^"]{8,}"' -- ; then
  echo "FAIL: possible secret found"; failures=$((failures + 1)); fi
[ "$failures" -eq 0 ] && echo "Source check passed"
exit $((failures > 0))
