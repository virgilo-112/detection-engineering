#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="${1:?Container name required}"
RULE_PATH="${2:?Rule path required}"
COMPATIBILITY="${3:-none}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RULE_FILE="$ROOT_DIR/$RULE_PATH"

BASE_RULE="/var/ossec/ruleset/rules/0575-win-base_rules.xml"
BACKUP_RULE="/tmp/0575-win-base_rules.xml.ci-backup"

echo "==> Checking prerequisites"

docker inspect "$CONTAINER" >/dev/null
test -f "$RULE_FILE"

case "$COMPATIBILITY" in
    none)
        echo "==> No Logtest compatibility modifications required"
        ;;
    windows_eventchannel_json)
        echo "==> Windows EventChannel JSON compatibility selected"
        ;;
    *)
        echo "[ERROR] Unsupported Logtest compatibility mode: $COMPATIBILITY"
        exit 1
        ;;
esac

echo "==> Deploying candidate rule"

docker cp "$RULE_FILE" \
    "$CONTAINER:/var/ossec/etc/rules/$(basename "$RULE_FILE")"

echo "==> Restarting staging Manager"

docker exec "$CONTAINER" /var/ossec/bin/wazuh-control restart

echo "==> Waiting for Wazuh analysis engine"

READY=false

for i in {1..30}; do
    STATUS=$(docker exec "$CONTAINER" \
        /var/ossec/bin/wazuh-control status 2>/dev/null || true)

    if grep -q "wazuh-analysisd is running" <<< "$STATUS"; then
        READY=true
        echo "Wazuh analysis engine is ready"
        break
    fi

    sleep 5
done

if [[ "$READY" != true ]]; then
    echo "[FAIL] Wazuh analysis engine failed to start"
    docker logs "$CONTAINER"
    exit 1
fi

if [[ "$COMPATIBILITY" == "windows_eventchannel_json" ]]; then
    echo "==> Preparing EventChannel-compatible Logtest"

    docker exec "$CONTAINER" cp "$BASE_RULE" "$BACKUP_RULE"

    docker exec "$CONTAINER" sh -c \
        "sed -i \
        -e '/<category>ossec<\\/category>/d' \
        -e 's#<decoded_as>windows_eventchannel</decoded_as>#<decoded_as>json</decoded_as>#' \
        '$BASE_RULE'"
fi

echo "[PASS] Suite Manager prepared"
