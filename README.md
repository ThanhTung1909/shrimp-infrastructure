### Shrimp IoT Platform - Infrastructure

Đây là kho chứa cấu hình hạ tầng trung tâm cho dự án Hệ thống giám sát vuông tôm. Kho này quản lý các dịch vụ nền tảng (Cơ sở dữ liệu, Message Brokers) phục vụ cho môi trường Development nội bộ (Local) và Cloud VPS.

## Kiến trúc Dịch vụ

Hạ tầng bao gồm 3 lõi chính chạy qua Docker Compose:

1. **TimescaleDB (PostgreSQL 16):** Cơ sở dữ liệu quan hệ tối ưu hóa cho chuỗi thời gian (Time-series data) từ cảm biến IoT. Đã được tích hợp **Tự động Khởi tạo Schema & Nạp Dữ Liệu Mẫu (Auto DB Initialization & Seeding)**.
2. **RabbitMQ (3.13):** Message Broker điều phối các luồng sự kiện nội bộ giữa các microservices (Backend & AI).
3. **Eclipse Mosquitto (2.0):** MQTT Broker đóng vai trò cổng giao tiếp trực tiếp với thiết bị ESP32 tại trạm đo.

## Hướng dẫn Khởi chạy Môi trường Local

Yêu cầu hệ thống: Máy tính đã cài đặt **Docker** và **Docker Compose**.

**Bước 1: Thiết lập biến môi trường**
Sao chép tệp cấu hình mẫu và đổi tên thành `.env`:

```bash
cp .env.example .env
```

**Bước 2: Khởi động hệ thống (Tự động nạp DDL Schema và Seed Data)**
```bash
docker compose up -d
```
> **Lưu ý**: Lần đầu chạy, Docker sẽ tự động nạp toàn bộ cấu trúc bảng DDL và dữ liệu mẫu (Ao nuôi, Thiết bị IoT, Ngưỡng chỉ số, Cảnh báo, Telemetry, và **Tài khoản Admin**) vào CSDL.

**Bước 3: Thông tin Điểm truy cập**
- **TimescaleDB**: `localhost:5432` (User: `postgres` / Pass: `LocalSecretPass!23` / DB: `shrimp_local_db`)
- **RabbitMQ Dashboard**: `http://localhost:15672` (User: `admin` / Pass: `admin123`)
- **MQTT Broker**: `mqtt://localhost:1883`

---

## 🔑 Tài Khoản Khởi Tạo Mặc Định (Seed Users)

- **Tài khoản Admin**:
  - Email: `admin@aquasense.vn`
  - SĐT: `0900000000`
  - Mật khẩu: `AdminPassword123!`
  - Role: `ADMIN`
- **Tài khoản Manager mẫu**:
  - Email: `manager@example.com`
  - SĐT: `0933888999`
  - Mật khẩu: `admin`
- **Tài khoản Farmer mẫu**:
  - SĐT: `0908123456`
  - Mật khẩu: `password123`

---

## ⚙️ Các Tiện Ích Quản Lý CSDL (Database Scripts)

1. **Tái nạp Dữ liệu Mẫu (Re-seed data cho container đang chạy)**:
   ```bash
   ./postgres/scripts/seed.sh
   ```

2. **Xóa sạch và Làm mới CSDL hoàn toàn (Reset DB Volume)**:
   ```bash
   ./postgres/scripts/reset-db.sh
   ```
