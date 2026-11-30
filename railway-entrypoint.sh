#!/bin/bash
# Railway entrypoint for Fider. It checks the variables, waits for Postgres, runs the
# migrations, creates the board and its administrator from variables on the first boot
# (so nobody can claim the empty site's sign-up page first), turns tenant sign-up off, and
# picks the email sender. Any setup problem shows a notice page instead of a crash loop.
set -u
cd /app

PORT="${PORT:-3000}"
notice() { exec /usr/local/bin/railway-helper notice "$PORT" "$1"; }

[ -n "${DATABASE_URL:-}" ] || notice "DATABASE_URL is empty. It should point at the Postgres service: postgres://USER:PASSWORD@HOST:5432/DB."
JWT_SECRET="${JWT_SECRET:-}"
[ "${#JWT_SECRET}" -ge 32 ] || notice "JWT_SECRET must be at least 32 characters. Set it back to a long random value, for example \${{secret(64)}}."
case "${BASE_URL:-}" in
  http://?*|https://?*) BASE_URL="${BASE_URL%/}" ;;
  *) notice "BASE_URL must be the address people open Fider at, starting with https://, for example https://\${{RAILWAY_PUBLIC_DOMAIN}}. It is \"${BASE_URL:-}\"." ;;
esac
export BASE_URL HOST_MODE=single SIGNUP_DISABLED=true
export EMAIL_NOREPLY="${EMAIL_NOREPLY:-noreply@${RAILWAY_PUBLIC_DOMAIN:-example.com}}"

# Email: Mailgun's HTTP API works on every Railway plan; SMTP only on Pro, since Railway
# blocks outbound SMTP below it. With neither, emails go to a local server that writes
# them to the deploy logs, so the administrator can still sign in with the code there.
if [ -n "${EMAIL_MAILGUN_API:-}" ]; then
  [ -n "${EMAIL_MAILGUN_DOMAIN:-}" ] || notice "EMAIL_MAILGUN_API is set but EMAIL_MAILGUN_DOMAIN is empty. Set the domain you send from in Mailgun, or clear both."
  export EMAIL=mailgun
  echo "railway: sending email through Mailgun ($EMAIL_MAILGUN_DOMAIN)"
elif [ -n "${EMAIL_SMTP_HOST:-}" ]; then
  export EMAIL=smtp EMAIL_SMTP_PORT="${EMAIL_SMTP_PORT:-587}"
  echo "railway: sending email through $EMAIL_SMTP_HOST:$EMAIL_SMTP_PORT (Railway allows outbound SMTP on Pro only)"
else
  export EMAIL=smtp EMAIL_SMTP_HOST=127.0.0.1 EMAIL_SMTP_PORT=2525 EMAIL_SMTP_ENABLE_STARTTLS=false
  unset EMAIL_SMTP_USERNAME EMAIL_SMTP_PASSWORD
  /usr/local/bin/railway-helper smtp-log 127.0.0.1:2525 &
  echo "railway: no email provider set; emails (sign-in codes and links) are written to these logs"
fi

err=""
for _ in $(seq 1 60); do
  err="$(psql "$DATABASE_URL" -XAtqc 'select 1' 2>&1 >/dev/null)" && break
  case "$err" in *authentication*|*"does not exist"*|*"invalid"*) break ;; esac
  sleep 3
done
[ -z "$err" ] || notice "Fider can't reach its database: ${err%%$'\n'*}. Check DATABASE_URL and that the Postgres service is running."

./fider migrate || notice "The database migrations failed; the deploy logs show why."

# First boot only: the board and its administrator. Later boots leave both alone, so
# changing these variables afterwards changes nothing (use Fider's own settings).
has_board="$(psql "$DATABASE_URL" -XAtqc 'select count(*) from tenants' 2>/dev/null)"
if [ "$has_board" = "0" ]; then
ADMIN_EMAIL="$(printf '%s' "${ADMIN_EMAIL:-}" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
[[ "$ADMIN_EMAIL" =~ ^[^@]+@[^@]+\.[^@]+$ ]] || notice "ADMIN_EMAIL must be an email address; it is \"$ADMIN_EMAIL\". The administrator signs in with it, and the board is created once it is fixed."
STAMP="$(head -c 96 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 64)"
created="$(psql "$DATABASE_URL" -XAtq -v ON_ERROR_STOP=1 \
  -v board="${BOARD_NAME:-Feedback}" -v locale="${LOCALE:-en}" -v aname="${ADMIN_NAME:-Admin}" \
  -v email="$ADMIN_EMAIL" -v stamp="$STAMP" <<'SQL'
BEGIN;
LOCK TABLE tenants IN EXCLUSIVE MODE;
WITH t AS (
  INSERT INTO tenants (name, subdomain, created_at, cname, invitation, welcome_message, status,
                       is_private, custom_css, logo_bkey, locale, is_email_auth_allowed,
                       is_feed_enabled, prevent_indexing, is_moderation_enabled)
  SELECT :'board', 'default', now(), '', '', '', 1, false, '', '', :'locale', true, true, true, false
  WHERE NOT EXISTS (SELECT 1 FROM tenants)
  RETURNING id)
INSERT INTO users (name, email, created_at, tenant_id, role, status, avatar_type, avatar_bkey, security_stamp)
SELECT :'aname', :'email', now(), t.id, 3, 1, 2, '', :'stamp' FROM t
RETURNING email;
COMMIT;
SQL
)" || notice "Creating the board and its administrator failed; the deploy logs show why."
if [ -n "$created" ]; then
  echo "railway: created the board \"${BOARD_NAME:-Feedback}\" with administrator $ADMIN_EMAIL; sign in at $BASE_URL/signin with that email"
fi
fi

exec ./fider "$@"
