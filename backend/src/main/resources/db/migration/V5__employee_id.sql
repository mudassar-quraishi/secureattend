-- ============================================================
-- SecureAttend — V5 Faculty Employee ID Support
-- Adds college-assigned employee_id for faculty accounts and
-- profile change requests.
-- ============================================================

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS employee_id VARCHAR(100);

ALTER TABLE profile_change_requests
    ADD COLUMN IF NOT EXISTS employee_id VARCHAR(100);

CREATE INDEX IF NOT EXISTS idx_users_employee_id ON users (employee_id);

