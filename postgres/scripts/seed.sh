#!/usr/bin/env bash
# Script tái nạp seed data vào PostgreSQL container đang chạy
set -e

CONTAINER_NAME="local_timescaledb"
DB_USER="${DB_USER:-postgres}"
DB_NAME="${DB_NAME:-shrimp_local_db}"

echo "🌱 Đang nạp dữ liệu mẫu vào container ${CONTAINER_NAME} (Database: ${DB_NAME})..."

docker exec -i "${CONTAINER_NAME}" psql -U "${DB_USER}" -d "${DB_NAME}" -f /docker-entrypoint-initdb.d/02_seed_data.sql

echo "✅ Nạp dữ liệu mẫu và tài khoản Admin thành công!"
