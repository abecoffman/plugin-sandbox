# plugin-sandbox

A disposable, real WordPress install for testing the shared plugins in
`../wp-plugins/` (webp-generator, affiliate-link-manager) in isolation
from honestlywtf/honestlyyum. See the `plugin-sandbox-wp-instance`
project memory for the full story.

This repo tracks only the *tooling* around the sandbox, not the
WordPress install itself (`httpdocs/`, gitignored, rebuildable via
`bin/setup-sandbox.sh`):

- `bin/setup-sandbox.sh` — rebuilds the WP core install, DB, vhost,
  and plugin symlinks from scratch. Needs `SANDBOX_DB_PASS`/
  `SANDBOX_ADMIN_PASS` env vars on first run. Does not touch
  `/etc/hosts` or restart httpd (needs sudo) -- prints those two
  commands for you to run yourself at the end.
- `bin/reset-e2e-fixtures.sh` — restores the browsable `wp_plugin_sandbox`
  DB to `db-baseline.sql`'s clean state. Each plugin's E2E suite calls
  this before running.
- `db-baseline.sql` — a clean snapshot (WordPress's own default post,
  both plugins active, no other content) taken once. Not a fixture for
  any specific test -- individual E2E specs create whatever posts they
  need themselves.

The separate `wp_plugin_sandbox_test` database (used by each plugin's
`composer test:integration` tier) is unrelated to any of this -- it's
owned entirely by WordPress's own `WP_UnitTestCase` transaction
rollback, never touched by these scripts.
