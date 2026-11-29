#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="${1:?Container name required}"
RULE_PATH="${2:?Rule path required}"
EVENT_FILE="${3:?Event file required}"
EXPECTED_RESULT="${4:?Expected result required}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

RULE_FILE="$ROOT_DIR/$RULE_PATH"

echo "==> Checking prerequisites"

docker inspect "$CONTAINER" >/dev/null
test -f "$RULE_FILE"
test -f "$EVENT_FILE"

if [[ "$EXPECTED_RESULT" != "trigger" &&
      "$EXPECTED_RESULT" != "no_trigger" ]]; then
    echo "[ERROR] Expected result must be trigger or no_trigger"
    exit 1
fi

if ! python -m json.tool "$EVENT_FILE" >/dev/null; then
    echo "[ERROR] Invalid JSON event"
    exit 1
fi

echo "==> Extracting rule IDs"

RULE_IDS_OUTPUT="$(python - "$RULE_FILE" <<'PY'
import sys
import xml.etree.ElementTree as ET

root = ET.parse(sys.argv[1]).getroot()

for rule in root.iter("rule"):
    rule_id = rule.get("id")
    if rule_id:
        print(rule_id)
PY
)"

mapfile -t RULE_IDS <<< "$RULE_IDS_OUTPUT"

if [[ ${#RULE_IDS[@]} -eq 0 ]]; then
    echo "[ERROR] No rule IDs found in $RULE_PATH"
    exit 1
fi

echo "Rules under test: ${RULE_IDS[*]}"
echo "Expected behavior: $EXPECTED_RESULT"

echo "==> Running detection test"

if ! OUTPUT="$(docker exec -i "$CONTAINER" \
    /var/ossec/bin/wazuh-logtest < "$EVENT_FILE" 2>&1)"; then
    echo "$OUTPUT"
    echo "[ERROR] wazuh-logtest execution failed"
    exit 1
fi

echo "$OUTPUT"

MATCHED_RULE=""
MATCHED_LEVEL=""

for rule_id in "${RULE_IDS[@]}"; do
    MATCHED_LINE="$(grep -F "id: '$rule_id'" <<< "$OUTPUT" | tail -n 1 || true)"

    if [[ -n "$MATCHED_LINE" ]]; then
        MATCHED_RULE="$rule_id"

        MATCHED_LEVEL="$(awk -v id="$rule_id" '
            $0 ~ "id: \047" id "\047" {
                found=1
                next
            }
            found && $1 == "level:" {
                gsub(/\047/, "", $2)
                print $2
                exit
            }
        ' <<< "$OUTPUT")"

        break
    fi
done

if [[ -n "$MATCHED_RULE" ]]; then
    ACTUAL_RESULT="trigger"
else
    ACTUAL_RESULT="no_trigger"
fi

if [[ "$ACTUAL_RESULT" == "$EXPECTED_RESULT" ]]; then
    TEST_STATUS="PASS"
else
    TEST_STATUS="FAIL"
fi

echo
echo "========== DETECTION TEST RESULT =========="
echo "Rule file:       $RULE_PATH"
echo "Rule IDs:        ${RULE_IDS[*]}"
echo "Expected:        $EXPECTED_RESULT"
echo "Actual:          $ACTUAL_RESULT"
echo "Matched rule:    ${MATCHED_RULE:-None}"
echo "Alert level:     ${MATCHED_LEVEL:-N/A}"
echo "Verdict:         $TEST_STATUS"
echo "==========================================="

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    {
        echo "rule_path=$RULE_PATH"
        echo "rule_ids=${RULE_IDS[*]}"
        echo "expected_result=$EXPECTED_RESULT"
        echo "actual_result=$ACTUAL_RESULT"
        echo "matched_rule=$MATCHED_RULE"
        echo "matched_level=$MATCHED_LEVEL"
        echo "test_status=$TEST_STATUS"
    } >> "$GITHUB_OUTPUT"
fi

if [[ "$TEST_STATUS" == "FAIL" ]]; then
    echo "[FAIL] Actual detection behavior did not match expectations"
    exit 1
fi

echo "[PASS] Detection behavior matches expectations"
