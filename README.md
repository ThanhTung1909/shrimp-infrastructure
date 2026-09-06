### Shrimp IoT Platform - Infrastructure

Đây là kho chứa cấu hình hạ tầng trung tâm cho dự án Hệ thống giám sát vuông tôm. Kho này quản lý các dịch vụ nền tảng (Cơ sở dữ liệu, Message Brokers) phục vụ cho môi trường Development nội bộ (Local) và Cloud VPS.

## Kiến trúc Dịch vụ

Hạ tầng bao gồm 3 lõi chính chạy qua Docker Compose:

1. **TimescaleDB (PostgreSQL 16):** Cơ sở dữ liệu quan hệ tối ưu hóa cho chuỗi thời gian (Time-series data) từ cảm biến IoT.
2. **RabbitMQ (3.13):** Message Broker điều phối các luồng sự kiện nội bộ giữa các microservices (Backend & AI).
3. **Eclipse Mosquitto (2.0):** MQTT Broker đóng vai trò cổng giao tiếp trực tiếp với thiết bị ESP32 tại trạm đo.

## Hướng dẫn Khởi chạy Môi trường Local

Yêu cầu hệ thống: Máy tính đã cài đặt **Docker** và **Docker Compose**.

**Bước 1: Thiết lập biến môi trường**
Sao chép tệp cấu hình mẫu và đổi tên thành `.env`:

````bash
cp .env.example .env

**Bước 2: Khởi động hệ thống**
```bash
docker compose up -d

**Bước 3: Thông tin Điểm truy cập**
- TimescaleDB: localhost:5432 (Truy cập qua DBeaver/pgAdmin bằng user postgres)
- RabbitMQ Dashboard: http://localhost:15672 (User: admin / Pass: admin123)
- MQTT Broker: mqtt://localhost:1883
````
