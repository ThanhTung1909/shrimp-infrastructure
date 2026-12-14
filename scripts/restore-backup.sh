#!/usr/bin/env bash
set -euo pipefail

FORCE=false
if [[ "${1:-}" == "--force" ]]; then
  FORCE=true
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${INFRA_DIR}/.env.prod"
COMPOSE_FILE="${INFRA_DIR}/docker-compose.prod.yml"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Khong tim thay ${ENV_FILE}."
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

BACKUP_FILE="${DB_BACKUP_FILE:-shrimp_local_db_full_backup_20261201.sql}"
BACKUP_PATH="${INFRA_DIR}/postgres/backups/${BACKUP_FILE}"

if [[ ! -f "$BACKUP_PATH" ]]; then
  echo "Khong tim thay file backup: ${BACKUP_PATH}"
  exit 1
fi

echo "==> Khoi dong TimescaleDB container..."
docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" up -d timescaledb

echo "==> Cho TimescaleDB san sang..."
for i in $(seq 1 30); do
  if docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
    pg_isready -U "${DB_USER}" -d "${DB_NAME}" >/dev/null 2>&1; then
    break
  fi
  if [[ "$i" -eq 30 ]]; then
    echo "TimescaleDB khong san sang sau 60 giay."
    exit 1
  fi
  sleep 2
done

if [[ "$FORCE" == "false" ]]; then
  HAS_USERS_TABLE="$(docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
    psql -U "${DB_USER}" -d "${DB_NAME}" -tAc \
    "SELECT CASE WHEN to_regclass('public.users') IS NULL THEN 0 ELSE 1 END;" | tr -d '[:space:]')"

  EXISTING_USERS=0
  if [[ "$HAS_USERS_TABLE" == "1" ]]; then
    EXISTING_USERS="$(docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
      psql -U "${DB_USER}" -d "${DB_NAME}" -tAc \
      "SELECT count(*) FROM public.users;" | tr -d '[:space:]')"
  fi

  if [[ "${EXISTING_USERS:-0}" -gt 0 ]]; then
    echo "Database da co ${EXISTING_USERS} ban ghi trong bang users. Bo qua restore de tranh ghi de du lieu."
    echo "Neu muon ghi de toan bo database tu ban backup, hay chay: $0 --force"
    exit 1
  fi
fi

echo "==> Dang restore du lieu tu /backups/${BACKUP_FILE}..."
docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
  psql -v ON_ERROR_STOP=1 -U "${DB_USER}" -d "${DB_NAME}" -f "/backups/${BACKUP_FILE}"

echo "==> Kiem tra so luong ban ghi sau restore:"
docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" exec -T timescaledb \
  psql -U "${DB_USER}" -d "${DB_NAME}" -c "
    SELECT 'users' AS table_name, count(*) AS row_count FROM public.users
    UNION ALL SELECT 'farms', count(*) FROM public.farms
    UNION ALL SELECT 'pond', count(*) FROM public.pond
    UNION ALL SELECT 'device', count(*) FROM public.device
    UNION ALL SELECT 'telemetry_data', count(*) FROM public.telemetry_data
    UNION ALL SELECT 'alert', count(*) FROM public.alert
    ORDER BY table_name;
  "

echo "Restore du lieu thanh cong!"
