#!/usr/bin/env bash
#
# Convert README.md to readme.txt, and fail unless readme.txt is really made.
#
# `curl ... | php` succeeds even if the download fails: PHP prints the error page
# as it is and exits with 0. The release would then reach WordPress.org without
# readme.txt, so download the converter first and check it before running.
#
# Environment variables:
#   WP_README_ENV, WP_README_DIR  Passed to wp-readme.php.
#   WP_README_URL                 URL of the converter (for testing).

set -euo pipefail

error() {
	echo "::error::$1"
	exit 1
}

URL="${WP_README_URL:-https://raw.githubusercontent.com/fumikito/wp-readme/master/wp-readme.php}"
README="${WP_README_DIR:-.}/readme.txt"
SCRIPT=$(mktemp)
trap 'rm -f "$SCRIPT"' EXIT

# --retry covers 408, 429, and 5xx, with a growing wait (31 seconds in total).
curl -fsSL --retry 5 --retry-connrefused -o "$SCRIPT" "$URL" || error "Failed to download ${URL}."

if [ "$(head -c 5 "$SCRIPT")" != '<?php' ]; then
	error "${URL} did not return a PHP script."
fi

php "$SCRIPT"

if [ ! -s "$README" ]; then
	error "${README} was not generated."
fi
