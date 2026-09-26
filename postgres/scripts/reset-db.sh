#!/usr/bin/env bash
# Script xóa sạch Docker volumes và làm mới hoàn toàn cơ sở dữ liệu
set -e

echo "⚠️  Đang dừng containers và xóa sạch volume dữ liệu CSDL..."
docker compose down -v

echo "🚀 Đang khởi động lại môi trường Docker Compose (Database + RabbitMQ + Mosquitto)..."
docker compose up -d

echo "⌛ Đang chờ CSDL TimescaleDB sẵn sàng..."
sleep 5

echo "🎉 Hệ thống hạ tầng đã khởi tạo thành công với CSDL sạch và đầy đủ dữ liệu mẫu!"
