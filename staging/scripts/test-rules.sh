#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="wazuh-staging"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

RULE_PATH="${1:-rules/windows/powershell.xml}"
EVENT_INPUT="${2:-tests/windows/events/powershell_encoded_command.json}"
EXPECTED_RESULT="${3:-trigger}"

BASE_RULE="/var/ossec/ruleset/rules/0575-win-base_rules.xml"
BACKUP_RULE="/tmp/0575-win-base_rules.xml.ci-backup"

resolve_path() {
    if [[ "$1" = /* ]]; then
        printf '%s\n' "$1"
    else
        printf '%s\n' "$ROOT_DIR/$1"
    fi
}

RULE_FILE="$(resolve_path "$RULE_PATH")"
TEMP_EVENT_FILE=""

if [[ -f "$(resolve_path "$EVENT_INPUT")" ]]; then
    EVENT_FILE="$(resolve_path "$EVENT_INPUT")"
else
    echo "==> Treating second argument as raw JSON"

    TEMP_EVENT_FILE="$(mktemp)"
    printf '%s' "$EVENT_INPUT" > "$TEMP_EVENT_FILE"
    EVENT_FILE="$TEMP_EVENT_FILE"
fi

if ! python -m json.tool "$EVENT_FILE" > /dev/null; then
    echo "[ERROR] Invalid JSON event"
    exit 1
fi

cleanup_temp_event() {
    if [[ -n "$TEMP_EVENT_FILE" ]]; then
        rm -f "$TEMP_EVENT_FILE"
    fi
}

trap cleanup_temp_event EXIT

echo "==> Checking prerequisites"

docker inspect "$CONTAINER" >/dev/null
test -f "$RULE_FILE"
test -f "$EVENT_FILE"

if [[ "$EXPECTED_RESULT" != "trigger" &&
      "$EXPECTED_RESULT" != "no_trigger" ]]; then
    echo "[ERROR] Expected result must be trigger or no_trigger"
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

echo "==> Deploying candidate rule"

docker cp "$RULE_FILE" \
    "$CONTAINER:/var/ossec/etc/rules/$(basename "$RULE_FILE")"

echo "==> Restarting staging manager"

docker exec "$CONTAINER" /var/ossec/bin/wazuh-control restart

echo "==> Waiting for Wazuh analysis engine"

for i in {1..30}; do
    STATUS=$(docker exec "$CONTAINER" \
        /var/ossec/bin/wazuh-control status 2>/dev/null || true)

    if grep -q "wazuh-analysisd is running" <<< "$STATUS"; then
        echo "Wazuh analysis engine is ready"
        break
    fi

    if [[ "$i" -eq 30 ]]; then
        echo "[FAIL] Wazuh analysis engine failed to start"
        docker logs "$CONTAINER"
        exit 1
    fi

    sleep 5
done

echo "==> Preparing EventChannel-compatible Logtest"

docker exec "$CONTAINER" cp "$BASE_RULE" "$BACKUP_RULE"

restore_rules() {
    echo "==> Restoring original Wazuh base rules"

    if docker exec "$CONTAINER" test -f "$BACKUP_RULE"; then
        docker exec "$CONTAINER" cp "$BACKUP_RULE" "$BASE_RULE"
        docker exec "$CONTAINER" rm -f "$BACKUP_RULE"
    else
        echo "[ERROR] Backup not found; cannot restore base rules"
        return 1
    fi
}

cleanup() {
    restore_rules
    cleanup_temp_event
}

trap cleanup EXIT

docker exec "$CONTAINER" sh -c \
    "sed -i \
    -e '/<category>ossec<\\/category>/d' \
    -e 's#<decoded_as>windows_eventchannel</decoded_as>#<decoded_as>json</decoded_as>#' \
    '$BASE_RULE'"

echo "==> Running detection test"

OUTPUT="$(docker exec -i "$CONTAINER" \
    /var/ossec/bin/wazuh-logtest < "$EVENT_FILE" 2>&1 || true)"

echo "$OUTPUT"

MATCHED_RULE=""

for rule_id in "${RULE_IDS[@]}"; do
    if grep -Fq "id: '$rule_id'" <<< "$OUTPUT"; then
        MATCHED_RULE="$rule_id"
        break
    fi
done

if [[ "$EXPECTED_RESULT" == "trigger" ]]; then
    if [[ -z "$MATCHED_RULE" ]]; then
        echo "[FAIL] Expected a rule from $RULE_PATH to trigger"
        exit 1
    fi

    echo "[PASS] Rule $MATCHED_RULE triggered as expected"

else
    if [[ -n "$MATCHED_RULE" ]]; then
        echo "[FAIL] Rule $MATCHED_RULE triggered, but no trigger was expected"
        exit 1
    fi

    echo "[PASS] No rule from $RULE_PATH triggered, as expected"
fi
