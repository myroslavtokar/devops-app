#!/usr/bin/env bash
# Opens localhost:${LOCAL_PORT:-15432} -> RDS:5432 through the SSM tunnel host.
# Needs: terraform applied with enable_database=true enable_db_tunnel=true,
#        AWS CLI + session-manager-plugin (brew install --cask session-manager-plugin).
# Keep it running in its own terminal; Ctrl+C closes the tunnel.
set -euo pipefail
cd "$(dirname "$0")/.."   # infra/

LOCAL_PORT="${LOCAL_PORT:-15432}"
TARGET="$(terraform output -raw db_tunnel_instance_id)"
DB_HOST="$(terraform output -raw db_address)"
DB_PORT="$(terraform output -raw db_port)"

echo "Tunnel: localhost:${LOCAL_PORT} -> ${DB_HOST}:${DB_PORT} via ${TARGET}"
exec aws ssm start-session \
  --target "$TARGET" \
  --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "host=${DB_HOST},portNumber=${DB_PORT},localPortNumber=${LOCAL_PORT}"
