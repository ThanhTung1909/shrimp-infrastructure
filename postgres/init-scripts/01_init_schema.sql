-- 01_init_schema.sql
-- Khởi tạo Extensions, Custom Enums và Cấu trúc Bảng CSDL cho Hệ thống Shrimp IoT Platform

-- 1. Extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "timescaledb";

-- 2. Custom Enums
DO $$ BEGIN
    CREATE TYPE "role" AS ENUM ('ADMIN', 'MANAGER', 'FARMER');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "gender" AS ENUM ('MALE', 'FEMALE', 'OTHER');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "pondstatus" AS ENUM ('ACTIVE', 'HARVESTED', 'EMPTY');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "device_status" AS ENUM ('ONLINE', 'OFFLINE', 'MAINTENANCE');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "alert_level" AS ENUM ('WARNING', 'CRITICAL');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "alert_status" AS ENUM ('ACTIVE', 'RESOLVED');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE "risk_level" AS ENUM ('LOW', 'MEDIUM', 'HIGH');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- 3. Bảng Người dùng (users)
CREATE TABLE IF NOT EXISTS "users" (
    "user_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "full_name" VARCHAR(100) NOT NULL,
    "phone_number" VARCHAR(20) NOT NULL UNIQUE,
    "email" VARCHAR(150) UNIQUE,
    "gender" "gender",
    "date_of_birth" DATE,
    "password_hash" VARCHAR(255) NOT NULL,
    "role" "role" DEFAULT 'FARMER'::"role" NOT NULL,
    "fcm_token" VARCHAR(255),
    "is_active" BOOLEAN DEFAULT true NOT NULL,
    "must_change_password" BOOLEAN DEFAULT false NOT NULL,
    "token_version" INT DEFAULT 0 NOT NULL,
    "created_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "updated_at" TIMESTAMPTZ DEFAULT now() NOT NULL
);

-- 3.1 Bảng Phân phiên Người dùng (user_sessions)
CREATE TABLE IF NOT EXISTS "user_sessions" (
    "id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "user_id" UUID NOT NULL REFERENCES "users"("user_id") ON DELETE CASCADE,
    "refresh_token_hash" VARCHAR(64) NOT NULL,
    "token_family" UUID NOT NULL,
    "device_name" VARCHAR(255),
    "created_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "last_used_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "expires_at" TIMESTAMPTZ NOT NULL,
    "revoked_at" TIMESTAMPTZ,
    "revoke_reason" VARCHAR(100)
);

CREATE INDEX IF NOT EXISTS "idx_user_sessions_user_id" ON "user_sessions" ("user_id");
CREATE INDEX IF NOT EXISTS "idx_user_sessions_token_hash" ON "user_sessions" ("refresh_token_hash");
CREATE INDEX IF NOT EXISTS "idx_user_sessions_token_family" ON "user_sessions" ("token_family");

-- 4. Bảng Ao nuôi (pond)
CREATE TABLE IF NOT EXISTS "pond" (
    "pond_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "user_id" UUID NOT NULL REFERENCES "users"("user_id") ON DELETE CASCADE,
    "pond_name" VARCHAR(100) NOT NULL UNIQUE,
    "location" VARCHAR(255),
    "capacity" INT,
    "area_m2" DOUBLE PRECISION NOT NULL,
    "depth_m" DOUBLE PRECISION NOT NULL,
    "shrimp_density" INT NOT NULL,
    "status" "pondstatus" DEFAULT 'EMPTY'::"pondstatus" NOT NULL,
    "created_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "updated_at" TIMESTAMPTZ DEFAULT now() NOT NULL
);

-- 5. Bảng Thiết bị IoT (device) - Trạm đo Trung Tâm ESP32 (Kit tích hợp đa cảm biến)
-- Quan hệ: 1 Pond --- N Device (1 Ao có thể lắp 1 hoặc nhiều Trạm đo ESP32 tùy diện tích)
CREATE TABLE IF NOT EXISTS "device" (
    "device_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "pond_id" UUID NOT NULL REFERENCES "pond"("pond_id") ON DELETE CASCADE,
    "device_name" VARCHAR(100) NOT NULL, -- Tên trạm đo (VD: Trạm đo Trung Tâm ESP32 - Ao Thẻ 01)
    "mac_address" VARCHAR(50) NOT NULL UNIQUE, -- Địa chỉ MAC cứng của vi điều khiển ESP32 trong trạm
    "firmware_version" VARCHAR(50),
    "status" "device_status" DEFAULT 'OFFLINE'::"device_status" NOT NULL,
    "last_active_at" TIMESTAMPTZ,
    "created_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "updated_at" TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE INDEX IF NOT EXISTS "idx_device_status_last_active" ON "device" ("status", "last_active_at");

-- 6. Bảng Ngưỡng Cấu hình (threshold_config)
CREATE TABLE IF NOT EXISTS "threshold_config" (
    "config_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "pond_id" UUID NOT NULL REFERENCES "pond"("pond_id") ON DELETE CASCADE,
    "metric_name" VARCHAR(50) NOT NULL,
    "min_value" DOUBLE PRECISION NOT NULL,
    "max_value" DOUBLE PRECISION NOT NULL,
    "is_active" BOOLEAN DEFAULT true NOT NULL,
    CONSTRAINT "check_min_max" CHECK ("min_value" <= "max_value")
);

-- 7. Bảng Nhật ký Đo Thủ công (manual_test_log)
CREATE TABLE IF NOT EXISTS "manual_test_log" (
    "log_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "pond_id" UUID NOT NULL REFERENCES "pond"("pond_id") ON DELETE CASCADE,
    "tested_by" UUID NOT NULL REFERENCES "users"("user_id") ON DELETE RESTRICT,
    "nh3_value" DOUBLE PRECISION NOT NULL,
    "no2_value" DOUBLE PRECISION NOT NULL,
    "note" TEXT,
    "tested_at" TIMESTAMPTZ DEFAULT now() NOT NULL
);

-- 8. Bảng Dữ liệu Telemetry Cảm biến (telemetry_data)
CREATE TABLE IF NOT EXISTS "telemetry_data" (
    "id" BIGINT GENERATED ALWAYS AS IDENTITY,
    "recorded_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "device_id" UUID NOT NULL REFERENCES "device"("device_id") ON DELETE CASCADE,
    "temperature" DOUBLE PRECISION,
    "ph" DOUBLE PRECISION,
    "salinity" DOUBLE PRECISION,
    "dissolved_oxygen" DOUBLE PRECISION,
    "turbidity" DOUBLE PRECISION,
    "water_level" DOUBLE PRECISION,
    "is_buffered" BOOLEAN DEFAULT false NOT NULL,
    PRIMARY KEY ("id", "recorded_at")
);

CREATE INDEX IF NOT EXISTS "idx_telemetry_device_time" ON "telemetry_data" ("device_id", "recorded_at");
CREATE INDEX IF NOT EXISTS "telemetry_data_recorded_at_idx" ON "telemetry_data" ("recorded_at");

SELECT create_hypertable('telemetry_data', 'recorded_at', chunk_time_interval => INTERVAL '7 days', if_not_exists => TRUE);

-- 9. Bảng Cảnh báo Sự cố (alert)
CREATE TABLE IF NOT EXISTS "alert" (
    "alert_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "pond_id" UUID NOT NULL REFERENCES "pond"("pond_id") ON DELETE CASCADE,
    "device_id" UUID REFERENCES "device"("device_id") ON DELETE SET NULL,
    "message" TEXT,
    "resolved_by" UUID REFERENCES "users"("user_id") ON DELETE SET NULL,
    "metric_name" VARCHAR(50) NOT NULL,
    "triggered_value" DOUBLE PRECISION NOT NULL,
    "alert_level" "alert_level" DEFAULT 'WARNING'::"alert_level" NOT NULL,
    "status" "alert_status" DEFAULT 'ACTIVE'::"alert_status" NOT NULL,
    "created_at" TIMESTAMPTZ DEFAULT now() NOT NULL,
    "resolved_at" TIMESTAMPTZ,
    "resolution_note" TEXT
);

-- 10. Bảng Khuyến nghị AI (ai_recommendation)
CREATE TABLE IF NOT EXISTS "ai_recommendation" (
    "recommendation_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "alert_id" UUID NOT NULL UNIQUE REFERENCES "alert"("alert_id") ON DELETE CASCADE,
    "action_suggestion" TEXT NOT NULL,
    "chemical_dosage" VARCHAR(255)
);

-- 11. Bảng Dự báo AI (ai_prediction)
CREATE TABLE IF NOT EXISTS "ai_prediction" (
    "prediction_id" UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
    "pond_id" UUID NOT NULL REFERENCES "pond"("pond_id") ON DELETE CASCADE,
    "predicted_time" TIMESTAMPTZ NOT NULL,
    "predicted_do" DOUBLE PRECISION NOT NULL,
    "predicted_ph" DOUBLE PRECISION NOT NULL,
    "risk_score" DOUBLE PRECISION NOT NULL,
    "risk_level" "risk_level" NOT NULL
);
