#!/usr/bin/env bash
set -euo pipefail

# Rebuilds the plugin-sandbox WordPress install from scratch -- makes
# it reproducible instead of only existing because of one manual
# session. Idempotent-ish: safe to re-run, but DOES NOT drop/recreate
# the databases if they already exist (won't clobber real work).
#
# What this does NOT do: add the /etc/hosts entry (127.0.0.1
# plugin-sandbox.test) or restart httpd -- both need sudo, which this
# script deliberately never attempts. Run those two yourself:
#   echo "127.0.0.1 plugin-sandbox.test" | sudo tee -a /etc/hosts
#   brew services restart httpd
#
# Usage: bin/setup-sandbox.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SANDBOX_DIR="$(dirname "$SCRIPT_DIR")"
HTTPDOCS="$SANDBOX_DIR/httpdocs"
VHOSTS_CONF="/opt/homebrew/etc/httpd/extra/httpd-vhosts.conf"

DB_NAME="wp_plugin_sandbox"
DB_USER="sandboxadmin"

echo "==> WordPress core"
if [ ! -f "$HTTPDOCS/wp-load.php" ]; then
	mkdir -p "$HTTPDOCS"
	( cd "$HTTPDOCS" && php -d memory_limit=512M "$(which wp)" core download )
else
	echo "Already present, skipping."
fi

echo "==> Database + user"
if mysql -e "SHOW DATABASES LIKE '$DB_NAME';" | grep -q "$DB_NAME"; then
	echo "Database $DB_NAME already exists, leaving it as-is."
else
	if [ -z "${SANDBOX_DB_PASS:-}" ]; then
		echo "First-time setup: set SANDBOX_DB_PASS in the environment and re-run." >&2
		echo "e.g. SANDBOX_DB_PASS=\$(openssl rand -base64 18 | tr -d '/+=' | head -c 20) bin/setup-sandbox.sh" >&2
		exit 1
	fi
	mysql -e "CREATE DATABASE ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${SANDBOX_DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'127.0.0.1';
FLUSH PRIVILEGES;"
fi

echo "==> wp-config.php"
if [ ! -f "$HTTPDOCS/wp-config.php" ]; then
	if [ -z "${SANDBOX_DB_PASS:-}" ]; then
		echo "SANDBOX_DB_PASS not set -- can't write wp-config.php for a fresh DB user. Re-run with it set." >&2
		exit 1
	fi
	( cd "$HTTPDOCS" && wp config create --dbname="$DB_NAME" --dbuser="$DB_USER" --dbpass="$SANDBOX_DB_PASS" --dbhost=127.0.0.1 --skip-check )
else
	echo "Already present, skipping."
fi

echo "==> Apache vhost"
if grep -q "plugin-sandbox.test" "$VHOSTS_CONF" 2>/dev/null; then
	echo "vhost block already present, skipping."
else
	cat >> "$VHOSTS_CONF" <<VHOST

<VirtualHost *:8080>
    ServerName plugin-sandbox.test
    DocumentRoot "$HTTPDOCS"

    <Directory "$HTTPDOCS">
        Options Indexes FollowSymLinks
        AllowOverride All
        Require all granted
        DirectoryIndex index.php index.html
    </Directory>

    <FilesMatch \.php\$>
        SetHandler application/x-httpd-php
    </FilesMatch>

    ErrorLog "/opt/homebrew/var/log/httpd/plugin-sandbox.test-error_log"
    CustomLog "/opt/homebrew/var/log/httpd/plugin-sandbox.test-access_log" common
</VirtualHost>
VHOST
	httpd -t -f /opt/homebrew/etc/httpd/httpd.conf
	echo "vhost added -- run 'brew services restart httpd' to pick it up."
fi

echo "==> WordPress install"
if ! wp --path="$HTTPDOCS" core is-installed 2>/dev/null; then
	if [ -z "${SANDBOX_ADMIN_PASS:-}" ]; then
		echo "SANDBOX_ADMIN_PASS not set -- can't run wp core install. Re-run with it set." >&2
		exit 1
	fi
	( cd "$HTTPDOCS" && wp core install --url="http://plugin-sandbox.test:8080" --title="Plugin Sandbox" --admin_user=admin --admin_password="$SANDBOX_ADMIN_PASS" --admin_email=sandbox@plugin-sandbox.test --skip-email )
else
	echo "Already installed, skipping."
fi

echo "==> Plugin symlinks"
for plugin in webp-generator affiliate-link-manager; do
	link="$HTTPDOCS/wp-content/plugins/$plugin"
	target="$SANDBOX_DIR/../wp-plugins/$plugin"
	if [ -e "$link" ]; then
		echo "$plugin: already linked, skipping."
	else
		ln -s "$target" "$link"
		echo "$plugin: linked."
	fi
done
( cd "$HTTPDOCS" && wp plugin activate webp-generator affiliate-link-manager )

echo ""
echo "Done. Remaining manual steps if this is a fresh machine:"
echo "  echo \"127.0.0.1 plugin-sandbox.test\" | sudo tee -a /etc/hosts"
echo "  brew services restart httpd"
