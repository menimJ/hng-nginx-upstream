#!/usr/bin/env bash
set -euo pipefail

CURL="curl -sS -m 2 -D - -o /dev/null"   # 2s client cap; we only need headers
HDR() { $CURL "$1" | tr -d '\r'; }
HVAL() { awk -F': ' -v k="$2" 'BEGIN{IGNORECASE=1} tolower($1)==tolower(k){print $2}' <<<"$1"; }
CODE() { awk 'NR==1{print $2}' <<<"$1"; }

fail() { echo "❌ $*"; exit 1; }
ok()   { echo "✅ $*"; }

# -------- Discover expected headers from the apps directly --------
echo "→ Probing BLUE (8081) and GREEN (8082) directly…"
H_BLUE=$(HDR http://localhost:8081/version)   || fail "Blue not reachable on :8081"
H_GREEN=$(HDR http://localhost:8082/version)  || fail "Green not reachable on :8082"

POOL_BLUE=$(HVAL "$H_BLUE" "X-App-Pool")
POOL_GREEN=$(HVAL "$H_GREEN" "X-App-Pool")
RID_BLUE=$(HVAL "$H_BLUE" "X-Release-Id")
RID_GREEN=$(HVAL "$H_GREEN" "X-Release-Id")

[[ "$POOL_BLUE"  == "blue"  ]]  || fail "Expected X-App-Pool=blue on :8081, got '$POOL_BLUE'"
[[ "$POOL_GREEN" == "green" ]]  || fail "Expected X-App-Pool=green on :8082, got '$POOL_GREEN'"
echo "   BLUE release-id:  $RID_BLUE"
echo "   GREEN release-id: $RID_GREEN"

# -------- Baseline: all blue, all 200 --------
echo
echo "→ Baseline via Nginx (should be BLUE)…"
fails=0; nonblue=0; total=10
for i in $(seq 1 $total); do
  H=$(HDR http://localhost:8080/version) || true
  code=$(CODE "$H")
  pool=$(HVAL "$H" "X-App-Pool")
  rid=$(HVAL "$H" "X-Release-Id")
  [[ "$code" != "200" ]] && ((fails++))
  [[ "$pool" != "blue" ]] && ((nonblue++))
  # also assert release id matches blue's id
  [[ "$rid" != "$RID_BLUE" ]] && fail "Baseline header mismatch: expected X-Release-Id=$RID_BLUE, got '$rid'"
done
[[ $fails -eq 0 ]]    || fail "Baseline had $fails/$total non-200 responses"
[[ $nonblue -eq 0 ]]  || fail "Baseline had $nonblue/$total non-blue responses"
ok "Baseline OK — 10/10 are 200 from blue with correct release-id."

# -------- Induce downtime on BLUE --------
echo
echo "→ Inducing chaos on BLUE (500 mode)…"
curl -sS -X POST "http://localhost:8081/chaos/start?mode=error" >/dev/null || fail "Could not start chaos on blue"

# -------- Immediate switch check: very next GET must be green, 200 --------
echo "→ Immediate next request through Nginx must be GREEN…"
H=$(HDR http://localhost:8080/version) || true
code=$(CODE "$H")
pool=$(HVAL "$H" "X-App-Pool")
rid=$(HVAL "$H" "X-Release-Id")
[[ "$code" == "200" ]] || fail "Immediate request not 200 (got $code)"
[[ "$pool" == "green" ]] || fail "Immediate request not from green (got '$pool')"
[[ "$rid" == "$RID_GREEN" ]] || fail "Immediate X-Release-Id mismatch: expected $RID_GREEN, got '$rid'"
ok "Immediate switch OK — 200 from green with correct release-id."

# -------- Stability window (~10s): 0 non-200; >=95% green --------
echo
echo "→ Stability window (~10s): expect 0 non-200 and ≥95% green…"
fails=0; greens=0; total=0
deadline=$(( $(date +%s) + 10 ))
while (( $(date +%s) < deadline )); do
  H=$(HDR http://localhost:8080/version) || true
  code=$(CODE "$H")
  pool=$(HVAL "$H" "X-App-Pool")
  [[ "$code" != "200" ]] && ((fails++))
  [[ "$pool" == "green" ]] && ((greens++))
  ((total++))
done
pct_green=$(( greens * 100 / (total>0?total:1) ))
echo "   non-200: $fails / $total"
echo "   green   : $greens / $total (${pct_green}%)"
[[ $fails -eq 0 ]] || fail "Stability failed: found $fails non-200 responses"
[[ $pct_green -ge 95 ]] || fail "Stability failed: only ${pct_green}% green (<95%)"
ok "Stability OK — 0 non-200; ${pct_green}% green."

# -------- Cleanup --------
echo
echo "→ Stopping chaos on BLUE…"
curl -sS -X POST "http://localhost:8081/chaos/stop" >/dev/null || true
ok "All checks passed."
