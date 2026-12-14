#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${INFRA_DIR}/.env.prod"
COMPOSE_FILE="${INFRA_DIR}/docker-compose.prod.yml"
PASSWD_FILE="${INFRA_DIR}/mosquitto/prod/passwd"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Khong tim thay ${ENV_FILE}."
  exit 1
fi

if [[ ! -f "$PASSWD_FILE" ]]; then
  echo "==> Chua co file Mosquitto passwd, dang khoi tao..."
  "${SCRIPT_DIR}/init-mosquitto-auth.sh"
fi

cd "$INFRA_DIR"

if [[ "$#" -gt 0 ]]; then
  echo "==> Pull image moi nhat cho service: $*"
  docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" pull "$@"

  echo "==> Cap nhat va khoi dong lai service: $*"
  docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" up -d --no-deps --remove-orphans "$@"
  TARGETS=("$@")
else
  echo "==> Pull image moi nhat cho toan bo stack..."
  docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" pull

  echo "==> Khoi dong / cap nhat toan bo stack..."
  docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" up -d --remove-orphans
  TARGETS=(timescaledb redis rabbitmq mosquitto ai_service core_backend web caddy)
fi

echo "==> Cho cac container san sang..."
for svc in "${TARGETS[@]}"; do
  cid="$(docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" ps -q "$svc")"
  if [[ -z "$cid" ]]; then
    echo "Khong tim thay container cho service: $svc"
    exit 1
  fi

  for i in $(seq 1 45); do
    status="$(docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$cid")"
    if [[ "$status" == "healthy" || "$status" == "running" ]]; then
      echo "  [OK] $svc -> $status"
      break
    fi
    if [[ "$status" == "exited" || "$status" == "dead" ]]; then
      echo "  [FAIL] $svc exited unexpectedly"
      docker logs --tail 50 "$cid" || true
      exit 1
    fi
    if [[ "$i" -eq 45 ]]; then
      echo "  [TIMEOUT] $svc van o trang thai: $status"
      docker logs --tail 50 "$cid" || true
      exit 1
    fi
    sleep 2
  done
done

docker image prune -f >/dev/null 2>&1 || true
echo "Deploy thanh cong!"
