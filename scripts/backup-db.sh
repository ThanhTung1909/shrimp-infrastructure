#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${INFRA_DIR}/.env.prod"
COMPOSE_FILE="${INFRA_DIR}/docker-compose.prod.yml"
DAILY_DIR="${INFRA_DIR}/postgres/backups/daily"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Khong tim thay ${ENV_FILE}."
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

mkdir -p "$DAILY_DIR"
TIMESTAMP="$(date -u +%Y%m%d_%H%M%S)"
OUT_FILE="${DAILY_DIR}/aquasense_${TIMESTAMP}.sql.gz"

echo "[$(date -u +%FT%TZ)] Dang tao backup ${OUT_FILE}..."
docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
  pg_dump -U "${DB_USER}" -d "${DB_NAME}" --clean --if-exists | gzip > "$OUT_FILE"

if [[ -n "${GCS_BACKUP_BUCKET:-}" ]] && command -v gcloud >/dev/null 2>&1; then
  echo "[$(date -u +%FT%TZ)] Dang tai backup len ${GCS_BACKUP_BUCKET}..."
  gcloud storage cp "$OUT_FILE" "${GCS_BACKUP_BUCKET%/}/"
fi

find "$DAILY_DIR" -type f -name '*.sql.gz' -mtime +14 -delete
echo "[$(date -u +%FT%TZ)] Backup hoan tat."
