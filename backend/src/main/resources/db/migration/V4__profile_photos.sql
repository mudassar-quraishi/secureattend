-- ============================================================
-- SecureAttend — V4 Profile Photo Support
-- Tracks approved user profile avatar timestamps and pending
-- photo change flags (image bytes stored in face_photos with
-- photo_type = 'PROFILE' or 'PROFILE_PENDING').
-- ============================================================

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS profile_photo_updated_at TIMESTAMPTZ;

ALTER TABLE profile_change_requests
    ADD COLUMN IF NOT EXISTS has_photo_change BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS remove_photo BOOLEAN NOT NULL DEFAULT false;
