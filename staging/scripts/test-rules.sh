#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="wazuh-staging"
RULE_ID="100100"
RULE_LEVEL="12"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RULE_FILE="$ROOT_DIR/rules/windows/powershell.xml"
EVENT_FILE="$ROOT_DIR/tests/windows/events/powershell_encoded_command.json"

BASE_RULE="/var/ossec/ruleset/rules/0575-win-base_rules.xml"
BACKUP_RULE="/tmp/0575-win-base_rules.xml.ci-backup"

echo "==> Checking prerequisites"

docker inspect "$CONTAINER" >/dev/null
test -f "$RULE_FILE"
test -f "$EVENT_FILE"

echo "==> Deploying candidate rule"

docker cp "$RULE_FILE" "$CONTAINER:/var/ossec/etc/rules/powershell.xml"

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

    if [ "$i" -eq 30 ]; then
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
trap restore_rules EXIT

docker exec "$CONTAINER" sh -c \
    "sed -i \
    -e '/<category>ossec<\\/category>/d' \
    -e 's#<decoded_as>windows_eventchannel</decoded_as>#<decoded_as>json</decoded_as>#' \
    '$BASE_RULE'"

echo "==> Running detection test"

OUTPUT="$(docker exec -i "$CONTAINER" \
    /var/ossec/bin/wazuh-logtest < "$EVENT_FILE" 2>&1 || true)"

echo "$OUTPUT"

if ! grep -q "id: '$RULE_ID'" <<< "$OUTPUT"; then
    echo "[FAIL] Expected rule $RULE_ID was not triggered"
    exit 1
fi

if ! grep -q "level: '$RULE_LEVEL'" <<< "$OUTPUT"; then
    echo "[FAIL] Expected alert level $RULE_LEVEL was not returned"
    exit 1
fi

echo "[PASS] Rule $RULE_ID triggered at level $RULE_LEVEL"