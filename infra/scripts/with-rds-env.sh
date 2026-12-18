#!/usr/bin/env bash
# Runs a command with POSTGRES_URL pointing at RDS (through the local SSM tunnel).
#
#   infra/scripts/with-rds-env.sh pnpm db:migrate
#   infra/scripts/with-rds-env.sh pnpm dev
#
# The password is read from Secrets Manager at run time and exists only in this process's
# environment: it is never written to .env, to a file, or to the terminal.
# Config source:  host/port/db/user -> terraform outputs (not secret)
#                 password          -> Secrets Manager secret managed by RDS
set -euo pipefail
INFRA_DIR="$(cd "$(dirname "$0")/.." && pwd)"

LOCAL_PORT="${LOCAL_PORT:-15432}"
tf() { terraform -chdir="$INFRA_DIR" output -raw "$1"; }

SECRET_ARN="$(tf db_master_secret_arn)"
DB_NAME="$(tf db_name)"

SECRET_JSON="$(aws secretsmanager get-secret-value --secret-id "$SECRET_ARN" --query SecretString --output text)"
DB_USER="$(jq -r .username <<<"$SECRET_JSON")"
# URL-encode: a generated password may contain characters like : # ? % that break a URL.
DB_PASS="$(jq -r '.password | @uri' <<<"$SECRET_JSON")"
unset SECRET_JSON

# RDS for PostgreSQL 15+ rejects non-TLS connections (rds.force_ssl=1) -> sslmode=require.
export POSTGRES_URL="postgres://${DB_USER}:${DB_PASS}@localhost:${LOCAL_PORT}/${DB_NAME}?sslmode=require"
unset DB_PASS

exec "$@"
