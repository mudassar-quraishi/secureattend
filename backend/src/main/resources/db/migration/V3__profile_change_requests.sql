-- ============================================================
-- SecureAttend — V3 Profile Change Approval Requests
-- Supports immediate Admin profile updates, Faculty updates
-- approved by Admin, and Student updates approved by assigned
-- Faculty or Admin.
-- ============================================================

CREATE TABLE IF NOT EXISTS profile_change_requests (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID            NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    target_role     VARCHAR(20)     NOT NULL,
    status          VARCHAR(20)     NOT NULL DEFAULT 'PENDING',
    full_name       VARCHAR(255),
    username        VARCHAR(255),
    father_name     VARCHAR(255),
    branch          VARCHAR(255),
    section         VARCHAR(255),
    roll_no         VARCHAR(255),
    semester        INTEGER,
    reviewed_by     UUID            REFERENCES users(id) ON DELETE SET NULL,
    reviewed_at     TIMESTAMPTZ,
    review_note     VARCHAR(500),
    created_at      TIMESTAMPTZ     NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ     NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_profile_changes_status_role
    ON profile_change_requests (status, target_role, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_profile_changes_user_status
    ON profile_change_requests (user_id, status);
