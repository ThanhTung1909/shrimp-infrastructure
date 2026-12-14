#!/usr/bin/env bash
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Vui long chay script nay bang sudo: sudo $0"
  exit 1
fi

TARGET_USER="${SUDO_USER:-$USER}"
APP_DIR="/opt/aquasense"

echo "==> [1/6] Cap nhat he thong & cai dat goi co ban..."
apt-get update -y
apt-get install -y ca-certificates curl gnupg ufw fail2ban cron

echo "==> [2/6] Cai dat Docker Engine & Docker Compose plugin..."
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
  chmod a+r /etc/apt/keyrings/docker.gpg
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
    $(. /etc/os-release && echo "$VERSION_CODENAME") stable" | \
    tee /etc/apt/sources.list.d/docker.list >/dev/null
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

systemctl enable docker
systemctl start docker
usermod -aG docker "$TARGET_USER" || true

echo "==> [3/6] Cau hinh Swap 4GB (neu chua co)..."
if [[ ! -f /swapfile ]]; then
  fallocate -l 4G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  if ! grep -q '/swapfile' /etc/fstab; then
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
fi

echo "==> [4/6] Cau hinh UFW Firewall & Fail2Ban..."
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp comment 'SSH'
ufw allow 80/tcp comment 'HTTP ACME & Redirect'
ufw allow 443/tcp comment 'HTTPS & WSS'
ufw allow 1883/tcp comment 'Mosquitto MQTT (ESP32)'
ufw --force enable

systemctl enable fail2ban
systemctl start fail2ban

echo "==> [5/6] Tao thu muc trien khai ${APP_DIR}..."
mkdir -p "$APP_DIR"
chown -R "$TARGET_USER:$TARGET_USER" "$APP_DIR"

echo "==> [6/6] Dang ky cronjob backup database hang ngay luc 02:00..."
CRON_JOB="0 2 * * * ${APP_DIR}/shrimp-infrastructure/scripts/backup-db.sh >> /var/log/aquasense-backup.log 2>&1"
(crontab -u "$TARGET_USER" -l 2>/dev/null | grep -Fv "backup-db.sh" || true; echo "$CRON_JOB") | crontab -u "$TARGET_USER" -

echo "Hoan tat bootstrap GCP VM! Hay dang xuat va SSH lai de nhan quyen group docker cho user ${TARGET_USER}."
