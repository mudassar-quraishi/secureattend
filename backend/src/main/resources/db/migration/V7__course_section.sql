-- ============================================================
-- SecureAttend — V7 Course Section Support
-- Adds section column for courses so enrollment can enforce
-- branch + year + semester + section matching.
-- ============================================================

ALTER TABLE courses
    ADD COLUMN IF NOT EXISTS section VARCHAR(20);

