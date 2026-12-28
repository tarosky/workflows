#!/usr/bin/env bash
#
# Tests for actions/audit-security-notify/notify.sh.
#
#   bash tests/audit-security-notify/run.sh

set -uo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT="$ROOT/actions/audit-security-notify/notify.sh"
WORK=$(mktemp -d)
PORT=${PORT:-18504}
URL="http://127.0.0.1:$PORT"
export BODY_FILE="$WORK/body.json"

php -S "127.0.0.1:$PORT" "$ROOT/tests/audit-security-notify/router.php" > /dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER; rm -rf "$WORK"' EXIT
for _ in $(seq 1 50); do
	curl -s -o /dev/null "$URL/" && break
	sleep 0.1
done

FAILED=0

check() {
	if [ "$2" = "$3" ]; then
		echo "ok   - $1"
	else
		echo "FAIL - $1 (expected: $2, actual: $3)"
		FAILED=1
	fi
}

# run <findings JSON, or "-" for no file> <webhook URL>: sets OUTPUT, STATUS, and SENT.
run() {
	rm -f "$BODY_FILE" "$WORK/findings.json"
	[ "$1" = - ] || printf '%s' "$1" > "$WORK/findings.json"
	OUTPUT=$(GITHUB_REPOSITORY=example/plugin GITHUB_RUN_ID=1 FINDINGS_FILE="$WORK/findings.json" WEBHOOK_URL="$2" bash "$SCRIPT" 2>&1)
	STATUS=$?
	SENT=no
	[ -s "$BODY_FILE" ] && SENT=yes
	# Nothing from the findings may reach the log.
	case "$OUTPUT" in *SECRET*) check "the log has no findings" "no SECRET" "$OUTPUT" ;; esac
}

FINDINGS='[{"title":"SECRET <!channel> & more","severity":"high","location":"a.php:1","detail":"SECRET \"quoted\"","recommendation":"fix"},{"title":"SECRET 2"}]'

run '[]' "$URL/"
check "empty list: succeeds, sends nothing" "0 no" "$STATUS $SENT"
NOTHING_FOUND=$OUTPUT

run "$FINDINGS" "$URL/"
check "findings: succeeds and sends" "0 yes" "$STATUS $SENT"
check "the log is the same as when nothing was found" "$NOTHING_FOUND" "$OUTPUT"
check "one message per finding" "2" "$(wc -l < "$BODY_FILE" | tr -d ' ')"
check "mentions are disabled" "0" "$(jq -r .text "$BODY_FILE" | grep -c '<!channel>')"
check "the location is sent" "1" "$(jq -r .text "$BODY_FILE" | grep -c 'a.php:1')"

LONG=$(printf 'x%.0s' $(seq 1 45000))
run "[{\"title\":\"long\",\"detail\":\"$LONG\"},{\"title\":\"after the long one\"}]" "$URL/"
check "a long finding does not push out the next" "0 1" "$STATUS $(jq -r .text "$BODY_FILE" | grep -c 'after the long one')"

run "$FINDINGS" ""
check "no webhook: fails" "1 no" "$STATUS $SENT"

run "$FINDINGS" "$URL/error"
check "Slack refuses: fails" "1 no" "$STATUS $SENT"

run "$FINDINGS" "$URL/redirect"
check "redirect: fails" "1 no" "$STATUS $SENT"

run - "$URL/"
check "no file: fails" "1 no" "$STATUS $SENT"

run '' "$URL/"
check "empty file: fails" "1 no" "$STATUS $SENT"

run '[{"title": SECRET' "$URL/"
check "broken JSON: fails" "1 no" "$STATUS $SENT"

run '["SECRET"]' "$URL/"
check "unexpected JSON: fails" "1 no" "$STATUS $SENT"

run '[{"title":"SECRET"}] []' "$URL/"
check "several JSON values: fails" "1 no" "$STATUS $SENT"

exit $FAILED
