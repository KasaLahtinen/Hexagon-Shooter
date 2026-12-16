-- Hexagon Shooter High Score & Identity Schema (PostgreSQL 14+)
-- License: MIT (see ../LICENSE)

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS players (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idp_provider TEXT NOT NULL,
    idp_subject TEXT NOT NULL,
    handle TEXT NOT NULL,
    best_score INTEGER NOT NULL DEFAULT 0,
    best_max_combo INTEGER NOT NULL DEFAULT 0,
    best_app_version TEXT NOT NULL DEFAULT '',
    best_achieved_at TIMESTAMPTZ,
    banned BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (idp_provider, idp_subject)
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_players_handle_lower
    ON players (LOWER(handle));

CREATE INDEX IF NOT EXISTS idx_players_leaderboard
    ON players (best_score DESC, best_achieved_at ASC)
    WHERE banned = FALSE AND best_score > 0;

CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    platform TEXT NOT NULL,
    app_version TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_sessions_player_id
    ON sessions (player_id)
    WHERE revoked_at IS NULL;

CREATE TABLE IF NOT EXISTS device_codes (
    device_code_hash TEXT PRIMARY KEY,
    user_code TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL CHECK (status IN ('pending', 'approved', 'denied', 'consumed', 'expired')),
    player_id UUID REFERENCES players(id) ON DELETE CASCADE,
    pickup_token TEXT,
    platform TEXT NOT NULL,
    app_version TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_device_codes_expires_at
    ON device_codes (expires_at);

CREATE TABLE IF NOT EXISTS run_sessions (
    run_id UUID PRIMARY KEY,
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    nonce TEXT NOT NULL,
    app_version TEXT NOT NULL,
    platform TEXT NOT NULL,
    arch TEXT NOT NULL DEFAULT '',
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    consumed BOOLEAN NOT NULL DEFAULT FALSE,
    consumed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_run_sessions_player_id
    ON run_sessions (player_id, started_at DESC);

CREATE TABLE IF NOT EXISTS scores (
    id BIGSERIAL PRIMARY KEY,
    run_id UUID NOT NULL UNIQUE REFERENCES run_sessions(run_id),
    player_id UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    score INTEGER NOT NULL,
    max_combo INTEGER NOT NULL,
    bars_survived INTEGER NOT NULL,
    matches INTEGER NOT NULL,
    focus_matches INTEGER NOT NULL,
    mismatches INTEGER NOT NULL,
    powerups_collected INTEGER NOT NULL,
    duration_sec REAL NOT NULL,
    wall_elapsed_sec REAL NOT NULL,
    app_version TEXT NOT NULL,
    platform TEXT NOT NULL,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_scores_player_submitted
    ON scores (player_id, submitted_at DESC);

CREATE TABLE IF NOT EXISTS audit_rejections (
    id BIGSERIAL PRIMARY KEY,
    player_id UUID REFERENCES players(id) ON DELETE SET NULL,
    run_id UUID,
    reason TEXT NOT NULL,
    payload JSONB NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_audit_rejections_created_at
    ON audit_rejections (created_at DESC);
