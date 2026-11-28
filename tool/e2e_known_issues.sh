#!/usr/bin/env bash
# Runs each known-defect test on its own and says which defects still reproduce.
#   tool/e2e_known_issues.sh              headless
#   TZ=America/New_York tool/e2e_known_issues.sh    also exercises BUG-36 (daylight saving)
# Logs: build/e2e_known_issues/BUG-xx.log
set -u
cd "$(dirname "$0")/.."

out=build/e2e_known_issues
mkdir -p "$out"
open=0
fixed=0
skipped=0

for id in $(grep -oE "'BUG-[0-9]+" integration_test/flows/known_issues.dart | tr -d "'" | sort -u); do
  log="$out/$id.log"
  if flutter test test/e2e --dart-define=E2E_KNOWN_ISSUES=true --plain-name "$id " >"$log" 2>&1 </dev/null; then
    if grep -qE '\+0 ~[0-9]+' "$log"; then
      echo "SKIPPED  $id"
      skipped=$((skipped + 1))
    else
      echo "FIXED    $id  (move its test into a *_flows.dart file)"
      fixed=$((fixed + 1))
    fi
  else
    echo "OPEN     $id"
    open=$((open + 1))
  fi
done

echo
echo "$open still reproduce, $fixed pass, $skipped skipped."
