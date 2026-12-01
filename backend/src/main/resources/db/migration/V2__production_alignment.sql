-- ============================================================
-- SecureAttend — V2 Production Schema Alignment
-- Aligns V1 PostgreSQL schema with current JPA entities,
-- converts custom ENUM/JSONB types for clean JPA validation,
-- and adds persistent face_photos storage for review UI.
-- ============================================================

-- 1. Drop partial indexes referencing enum columns before altering column types
DROP INDEX IF EXISTS idx_scans_unique_attendance;
DROP INDEX IF EXISTS idx_review_queue_pending;

-- 2. Convert PostgreSQL native ENUM columns to VARCHAR(20) for @Enumerated(EnumType.STRING)
ALTER TABLE users
    ALTER COLUMN role TYPE VARCHAR(20) USING role::text;

ALTER TABLE sessions
    ALTER COLUMN status DROP DEFAULT,
    ALTER COLUMN status TYPE VARCHAR(20) USING status::text,
    ALTER COLUMN status SET DEFAULT 'ACTIVE';

ALTER TABLE scans
    ALTER COLUMN final_status TYPE VARCHAR(20) USING final_status::text;

ALTER TABLE review_queue
    ALTER COLUMN review_decision TYPE VARCHAR(20) USING review_decision::text;

DROP TYPE IF EXISTS user_role;
DROP TYPE IF EXISTS session_status;
DROP TYPE IF EXISTS scan_status;
DROP TYPE IF EXISTS review_decision;

-- Recreate partial unique / pending indexes with VARCHAR predicates
CREATE UNIQUE INDEX idx_scans_unique_attendance
    ON scans (session_id, student_id)
    WHERE final_status IN ('PRESENT', 'FLAGGED');

CREATE INDEX idx_review_queue_pending
    ON review_queue (scan_id)
    WHERE review_decision IS NULL;

-- 3. Align device_registrations.device_info with entity TEXT mapping
ALTER TABLE device_registrations
    ALTER COLUMN device_info TYPE TEXT USING device_info::text;

-- 4. Align users table with User entity
ALTER TABLE users
    ADD COLUMN IF NOT EXISTS username VARCHAR(255) UNIQUE,
    ADD COLUMN IF NOT EXISTS status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    ADD COLUMN IF NOT EXISTS branch VARCHAR(255),
    ADD COLUMN IF NOT EXISTS section VARCHAR(255),
    ADD COLUMN IF NOT EXISTS roll_no VARCHAR(255),
    ADD COLUMN IF NOT EXISTS father_name VARCHAR(255),
    ADD COLUMN IF NOT EXISTS semester INTEGER;

CREATE INDEX IF NOT EXISTS idx_users_status ON users (status);
CREATE INDEX IF NOT EXISTS idx_users_branch ON users (branch);

-- 5. Align courses table with Course entity
ALTER TABLE courses
    ADD COLUMN IF NOT EXISTS branch VARCHAR(255),
    ADD COLUMN IF NOT EXISTS course_year INTEGER,
    ADD COLUMN IF NOT EXISTS semester INTEGER,
    ADD COLUMN IF NOT EXISTS faculty_id UUID REFERENCES users(id) ON DELETE SET NULL,
    ADD COLUMN IF NOT EXISTS academic_session VARCHAR(255),
    ADD COLUMN IF NOT EXISTS course_type VARCHAR(255),
    ADD COLUMN IF NOT EXISTS credits INTEGER,
    ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT true;

CREATE INDEX IF NOT EXISTS idx_courses_faculty ON courses (faculty_id);
CREATE INDEX IF NOT EXISTS idx_courses_branch ON courses (branch);

-- 6. Persistent photo storage table (replaces ephemeral ./data/photos disk files)
CREATE TABLE IF NOT EXISTS face_photos (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    photo_type      VARCHAR(20)     NOT NULL,
    reference_id    UUID            NOT NULL,
    content_type    VARCHAR(50)     NOT NULL DEFAULT 'image/jpeg',
    image_bytes     BYTEA           NOT NULL,
    created_at      TIMESTAMPTZ     NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ     NOT NULL DEFAULT now(),
    CONSTRAINT uq_face_photos_type_ref UNIQUE (photo_type, reference_id)
);

CREATE INDEX IF NOT EXISTS idx_face_photos_ref ON face_photos (photo_type, reference_id);

-- 7. Composite index for fast per-student recent anomaly feature lookups
CREATE INDEX IF NOT EXISTS idx_anomaly_features_student_created
    ON anomaly_scan_features (student_id, created_at DESC);
