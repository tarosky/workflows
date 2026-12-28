#!/usr/bin/env bash
#
# Send suspected vulnerabilities found by plugin-audit to Slack.
#
#   FINDINGS_FILE=findings.json WEBHOOK_URL=https://... bash notify.sh
#
# The logs of public repositories are public. Never print the findings, how many
# there are, or whether there are any. The output is the same when nothing was found.

set -euo pipefail

REPO=${GITHUB_REPOSITORY:-unknown}
RUN_URL="${GITHUB_SERVER_URL:-https://github.com}/$REPO/actions/runs/${GITHUB_RUN_ID:-}"

fail() {
	echo "::error::$1"
	exit 1
}

# The audit writes [] when it found nothing, so a missing or broken file means
# that findings may have been lost. Errors of jq can quote the input: hide them.
FINDINGS=$(jq -ces 'if length == 1 and (.[0] | type == "array" and all(.[]; type == "object")) then .[0] else error end' "${FINDINGS_FILE:-}" 2> /dev/null) \
	|| fail "監査が非公開の結果ファイルを正しく書き出していません。監査を実行し直してください。"
COUNT=$(jq 'length' <<< "$FINDINGS")

if [ "$COUNT" -gt 0 ] && [ -z "${WEBHOOK_URL:-}" ]; then
	fail "非公開の通知先がありません。シークレット SLACK_WEBHOOK を設定してください。"
fi

# One message per finding, so that a long one does not push the others out.
for ((i = 0; i < COUNT; i++)); do
	# Slack accepts about one message per second.
	[ "$i" -eq 0 ] || sleep 1

	# Escaping &, <, and > also disables mentions such as <!channel>.
	RESPONSE=$(jq --argjson i "$i" --arg repo "$REPO" --arg run "$RUN_URL" '
		def text($max): tostring
			| if length > $max then .[0:$max] + "…（長いため省略）" else . end
			| gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;");
		length as $count | .[$i] | { text: ([
			":lock: *\($repo)* の監査で見つかった脆弱性の疑い（\($i + 1)/\($count)）",
			"*[\(.severity // "不明" | text(50))] \(.title // "無題" | text(300))*",
			"場所: \(.location // "不明" | text(500))",
			(.detail // "" | text(5000)),
			"対応案: \(.recommendation // "なし" | text(3000))",
			"AI による指摘なので、まず再現するか確認してください。修正を公開するまで、公開の Issue や PR に詳細を書かないでください。 <\($run)|実行ログ>"
		] | join("\n")) }
	' <<< "$FINDINGS" 2> /dev/null \
		| curl -sS --retry 3 --max-time 30 -X POST -H 'Content-Type: application/json' -d @- -w '\n%{http_code}' "$WEBHOOK_URL" 2> /dev/null) || RESPONSE=

	[ "$RESPONSE" = $'ok\n200' ] || fail "非公開の通知を送れませんでした。SLACK_WEBHOOK を確認し、監査を実行し直してください。"
done

echo "非公開の通知の処理が終わりました（結果はログに出しません）。"
