#!/usr/bin/env bash
#
# Tests for actions/wp-readme/wp-readme.sh.
#
#   bash tests/wp-readme/run.sh

set -uo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT="$ROOT/actions/wp-readme/wp-readme.sh"
WORK=$(mktemp -d)
PORT=${PORT:-18503}
export COUNT_FILE="$WORK/count"

php -S "127.0.0.1:$PORT" "$ROOT/tests/wp-readme/router.php" > /dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER; rm -rf "$WORK"' EXIT
for _ in $(seq 1 50); do
	curl -s -o /dev/null "http://127.0.0.1:$PORT/html" && break
	sleep 0.1
done

# Do not wait for the full backoff when the server never recovers.
mkdir "$WORK/bin"
printf '#!/usr/bin/env bash\nexec %s "$@" --retry-delay 1 --retry-max-time 3\n' "$(command -v curl)" > "$WORK/bin/curl"
chmod +x "$WORK/bin/curl"

FAILED=0

# run <expect: pass|fail> <name> <url>
run() {
	local expect=$1 name=$2 url=$3 output status made=no
	rm -rf "$WORK/files" "$COUNT_FILE" && mkdir "$WORK/files"
	output=$(cd "$WORK/files" && PATH="$WORK/bin:$PATH" WP_README_URL="$url" bash "$SCRIPT" 2>&1)
	status=$?
	[ -s "$WORK/files/readme.txt" ] && made=yes
	if { [ "$expect" = pass ] && [ $status -eq 0 ] && [ $made = yes ]; } || { [ "$expect" = fail ] && [ $status -ne 0 ] && [ $made = no ]; }; then
		echo "ok   - $name"
	else
		echo "FAIL - $name (exit $status, readme.txt: $made)"
		echo "$output" | sed 's/^/       /'
		FAILED=1
	fi
}

echo '<?php // Does nothing.' > "$WORK/noop.php"

run pass "recovers from a temporary 503" "http://127.0.0.1:$PORT/converter"
run fail "503 that does not recover" "http://127.0.0.1:$PORT/always503"
run fail "error page with 200" "http://127.0.0.1:$PORT/html"
run fail "readme.txt is not generated" "file://$WORK/noop.php"

exit $FAILED
