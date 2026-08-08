#!/usr/bin/env bash
set -euo pipefail

# Restores wp_plugin_sandbox (the browsable install, NOT
# wp_plugin_sandbox_test -- that one belongs entirely to the
# integration tier's WP_UnitTestCase transactions and is never touched
# here) from db-baseline.sql, a clean snapshot taken once with both
# plugins active and no content beyond WordPress's own default post.
#
# Run BEFORE each E2E suite run, not after -- robust against a
# previous run crashing mid-test and leaving fixture posts behind.
# Each plugin's own package.json wires this in as its `pretest:e2e`
# step; called directly here so it stays the single source of truth
# rather than being copy-pasted into every plugin repo.
#
# Usage: bin/reset-e2e-fixtures.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SANDBOX_DIR="$(dirname "$SCRIPT_DIR")"
BASELINE_SQL="$SANDBOX_DIR/db-baseline.sql"

if [ ! -f "$BASELINE_SQL" ]; then
	echo "Baseline snapshot not found at $BASELINE_SQL -- see bin/setup-sandbox.sh." >&2
	exit 1
fi

# wp-cli's own PHP 8.5 deprecation noise leaks onto stdout (not just
# stderr) on this environment -- the real value is always the last
# line, so `tail -1` strips it regardless of which stream it landed on.
wp_config_get() {
	wp --path="$SANDBOX_DIR/httpdocs" config get "$1" 2>/dev/null | tail -1
}

DB_NAME=$(wp_config_get DB_NAME)
DB_USER=$(wp_config_get DB_USER)
DB_PASS=$(wp_config_get DB_PASSWORD)
DB_HOST=$(wp_config_get DB_HOST)

mysql -u "$DB_USER" -p"$DB_PASS" -h "$DB_HOST" "$DB_NAME" < "$BASELINE_SQL"

echo "wp_plugin_sandbox restored to clean baseline."
