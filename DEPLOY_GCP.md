# Hướng Dẫn Triển Khai AquaSense Lên Google Cloud VPS & CI/CD

Tài liệu này hướng dẫn từng bước triển khai toàn bộ hệ thống **AquaSense** lên **Google Compute Engine (GCE)** với tên miền miễn phí `nip.io`, HTTPS tự động qua **Caddy**, xác thực MQTT **Mosquitto**, restore dữ liệu từ `shrimp_local_db_full_backup_20261201.sql`, và kích hoạt luồng **CI/CD GitHub Actions**.

---

## Bước 1: Tạo Static IP, VPC Firewall và GCE VM trên Google Cloud

Chạy các lệnh `gcloud` sau trên máy cá nhân (đã đăng nhập `gcloud auth login` và chọn đúng project):

```bash
# 1. Đặt biến cấu hình
export GCP_REGION=asia-southeast1
export GCP_ZONE=asia-southeast1-a

# 2. Cấp phát Static External IP
gcloud compute addresses create aquasense-ip --region=$GCP_REGION
gcloud compute addresses describe aquasense-ip --region=$GCP_REGION --format='get(address)'

# 3. Tạo Firewall Rules cho Web/API (80, 443) và ESP32 MQTT (1883)
gcloud compute firewall-rules create aquasense-allow-web-mqtt \
  --allow=tcp:80,tcp:443,tcp:1883 \
  --target-tags=aquasense-server \
  --description="Allow HTTP/HTTPS/WSS and MQTT for AquaSense"

# 4. Tạo GCE VM Ubuntu 24.04 LTS (e2-standard-2: 2 vCPU, 8 GB RAM, 40 GB disk)
gcloud compute instances create aquasense-vps \
  --zone=$GCP_ZONE \
  --machine-type=e2-standard-2 \
  --image-family=ubuntu-2404-lts-amd64 \
  --image-project=ubuntu-os-cloud \
  --boot-disk-size=40GB \
  --boot-disk-type=pd-balanced \
  --address=aquasense-ip \
  --tags=aquasense-server
```

Lưu lại **Static IP** (ví dụ `34.126.100.50`) để dùng ở các bước dưới.

---

## Bước 2: Bootstrap VM & Tải `shrimp-infrastructure`

SSH vào VM và chạy script cài đặt Docker, Swap 4GB, UFW, Fail2Ban và cronjob backup:

```bash
gcloud compute ssh aquasense-vps --zone=asia-southeast1-a

# Trên VM:
cd /tmp
git clone https://github.com/ThanhTung1909/shrimp-infrastructure.git
sudo bash /tmp/shrimp-infrastructure/scripts/bootstrap-gcp-vm.sh

# Thoát và SSH lại để nhận quyền docker group:
exit
```

SSH lại vào VM và di chuyển/clone repo vào `/opt/aquasense/shrimp-infrastructure`:

```bash
gcloud compute ssh aquasense-vps --zone=asia-southeast1-a

cd /opt/aquasense
git clone https://github.com/ThanhTung1909/shrimp-infrastructure.git
rm -rf /tmp/shrimp-infrastructure
```

---

## Bước 3: Cấu hình Tên miền Miễn phí (`nip.io`) & File `.env.prod`

Giả sử Static IP của VPS là `<VPS_IP>` (ví dụ `34.126.100.50`):
- **Web Dashboard**: `https://app.<VPS_IP>.nip.io`
- **Backend API & Socket.IO**: `https://api.<VPS_IP>.nip.io`
- **MQTT Broker (ESP32)**: `<VPS_IP>:1883`

```bash
cd /opt/aquasense/shrimp-infrastructure
cp .env.prod.example .env.prod
chmod 600 .env.prod

# Sinh 2 JWT secrets ngẫu nhiên 64 ký tự hex:
openssl rand -hex 32
openssl rand -hex 32

# Chỉnh sửa .env.prod: thay <VPS_IP>, điền mật khẩu mạnh cho DB/Redis/RabbitMQ/Mosquitto,
# JWT secrets, SMTP, Firebase FCM và eSMS.
nano .env.prod
```

---

## Bước 4: Khởi tạo Mosquitto Auth & Restore Dữ liệu Database

1. **Tạo file mật khẩu Mosquitto** (`mosquitto/prod/passwd`) cho `backend_service` và `esp32_device`:
   ```bash
   cd /opt/aquasense/shrimp-infrastructure
   ./scripts/init-mosquitto-auth.sh
   ```

2. **Khởi động TimescaleDB và Restore toàn bộ dữ liệu** từ `postgres/backups/shrimp_local_db_full_backup_20261201.sql`:
   ```bash
   ./scripts/restore-backup.sh
   ```
   *(Script tự kiểm tra nếu DB đã có dữ liệu sẽ dừng lại an toàn; truyền `--force` nếu muốn ghi đè lại từ đầu).*

3. **Đăng nhập GitHub Container Registry (GHCR)** trên VM (nếu repo/packages là Private, tạo GitHub PAT có quyền `read:packages`):
   ```bash
   echo "<GITHUB_PAT>" | docker login ghcr.io -u <GITHUB_USERNAME> --password-stdin
   ```

4. **Khởi động toàn bộ stack** (sau khi các repo ứng dụng đã build & push image lên GHCR):
   ```bash
   ./scripts/deploy.sh
   ```

---

## Bước 5: Cấu hình CI/CD GitHub Actions trên 4 Repositories

Mỗi repository cần cài đặt **Secrets** và **Variables** trong GitHub (`Settings -> Secrets and variables -> Actions`) để tự động Build → Push GHCR → SSH Deploy lên GCP VPS mỗi khi push vào nhánh `main`.

### 5.1. Tạo SSH Deploy Key dùng riêng cho GitHub Actions

Chạy trên VM (hoặc máy local) để tạo cặp khóa Ed25519 không passphrase:

```bash
# Trên VM:
ssh-keygen -t ed25519 -C "github-actions-deploy" -f ~/.ssh/github_deploy -N ""
cat ~/.ssh/github_deploy.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
cat ~/.ssh/github_deploy   # Copy toàn bộ Private Key này vào secret GCP_VPS_SSH_KEY
```

### 5.2. Bảng Secrets & Variables cần khai báo

| Repository | Secrets (`Actions secrets`) | Variables (`Actions variables`) |
| :--- | :--- | :--- |
| **`ThanhTung1909/shrimp-core-backend`** | `GCP_VPS_HOST` = `<VPS_IP>`<br>`GCP_VPS_USER` = `<SSH_USER>`<br>`GCP_VPS_SSH_KEY` = `<PRIVATE_KEY>`<br>`GCP_VPS_PORT` = `22` | `GCP_DEPLOY_ENABLED` = `true` |
| **`ThanhTung1909/shrimp-ai-service`** | Giống trên (`GCP_VPS_HOST`, `GCP_VPS_USER`, `GCP_VPS_SSH_KEY`, `GCP_VPS_PORT`) | `GCP_DEPLOY_ENABLED` = `true` |
| **`minhhoanghtm/aquasense-fe`** | Giống trên (`GCP_VPS_HOST`, `GCP_VPS_USER`, `GCP_VPS_SSH_KEY`, `GCP_VPS_PORT`) | `GCP_DEPLOY_ENABLED` = `true`<br>`VITE_API_BASE_URL` = `https://api.<VPS_IP>.nip.io`<br>`VITE_SOCKET_URL` = `https://api.<VPS_IP>.nip.io` |
| **`ThanhTung1909/shrimp-infrastructure`** | Giống trên (`GCP_VPS_HOST`, `GCP_VPS_USER`, `GCP_VPS_SSH_KEY`, `GCP_VPS_PORT`) | `GCP_DEPLOY_ENABLED` = `true` |

> **Lưu ý quan trọng**: Hãy đảm bảo các GHCR packages (`ghcr.io/thanhtung1909/shrimp-core-backend`, `ghcr.io/thanhtung1909/shrimp-ai-service`, `ghcr.io/minhhoanghtm/aquasense-fe`) được cấp quyền truy cập phù hợp (Public hoặc dùng cùng tài khoản/PAT có quyền `read:packages` trên VM).

---

## Bước 6: Kết nối Thiết bị ESP32, Mobile App & Vận hành

1. **Firmware ESP32** (`esp32-real-firmware/esp32_aquasense/config.h`):
   ```c
   #define MQTT_SERVER   "<VPS_IP>"
   #define MQTT_PORT     1883
   #define MQTT_USER     "esp32_device"
   #define MQTT_PASSWORD "<GIA_TRI_MQTT_DEVICE_PASS_TRONG_.env.prod>"
   ```

2. **Mobile App** (`shrimp-mobile-app/.env`):
   ```env
   EXPO_PUBLIC_APP_ENV=production
   EXPO_PUBLIC_API_URL=https://api.<VPS_IP>.nip.io
   ```

3. **Truy cập RabbitMQ Dashboard hoặc TimescaleDB an toàn qua SSH Tunnel** (do cổng `15672` và `5432` bị khóa từ Internet):
   ```bash
   gcloud compute ssh aquasense-vps --zone=asia-southeast1-a -- -L 15672:127.0.0.1:15672 -L 5432:127.0.0.1:5432
   # Sau đó mở trình duyệt trên máy cá nhân: http://localhost:15672
   ```
