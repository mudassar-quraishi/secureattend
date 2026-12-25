-- ============================================================
-- SecureAttend — V6 Student Year of Study Support
-- Adds study_year column (1..4) for student accounts and
-- profile change requests.
-- ============================================================

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS study_year INTEGER;

ALTER TABLE profile_change_requests
    ADD COLUMN IF NOT EXISTS study_year INTEGER;

