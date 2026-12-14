#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INFRA_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${INFRA_DIR}/.env.prod"
PASSWD_DIR="${INFRA_DIR}/mosquitto/prod"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Khong tim thay ${ENV_FILE}. Hay copy tu .env.prod.example va dien gia tri that."
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

BACKEND_USER="${MQTT_BACKEND_USER:-backend_service}"
BACKEND_PASS="${MQTT_BACKEND_PASS:-}"
DEVICE_USER="${MQTT_DEVICE_USER:-esp32_device}"
DEVICE_PASS="${MQTT_DEVICE_PASS:-}"

if [[ -z "$BACKEND_PASS" || "$BACKEND_PASS" == CHANGE_ME* ]]; then
  echo "MQTT_BACKEND_PASS chua duoc cau hinh hop le trong .env.prod"
  exit 1
fi

if [[ -z "$DEVICE_PASS" || "$DEVICE_PASS" == CHANGE_ME* ]]; then
  echo "MQTT_DEVICE_PASS chua duoc cau hinh hop le trong .env.prod"
  exit 1
fi

mkdir -p "$PASSWD_DIR"

docker run --rm \
  --entrypoint sh \
  -v "${PASSWD_DIR}:/mosquitto/config" \
  -e BACKEND_USER="$BACKEND_USER" \
  -e BACKEND_PASS="$BACKEND_PASS" \
  -e DEVICE_USER="$DEVICE_USER" \
  -e DEVICE_PASS="$DEVICE_PASS" \
  eclipse-mosquitto:2.0 \
  -c 'mosquitto_passwd -b -c /mosquitto/config/passwd "$BACKEND_USER" "$BACKEND_PASS" && \
      mosquitto_passwd -b /mosquitto/config/passwd "$DEVICE_USER" "$DEVICE_PASS" && \
      chown 1883:1883 /mosquitto/config/passwd && \
      chmod 0700 /mosquitto/config/passwd'

echo "Da tao thanh cong Mosquitto passwd tai ${PASSWD_DIR}/passwd cho user '${BACKEND_USER}' va '${DEVICE_USER}'."
