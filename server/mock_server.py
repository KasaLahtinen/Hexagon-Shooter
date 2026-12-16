#!/usr/bin/env python3
"""
Local mock server and reference anti-cheat implementation for Hexagon Shooter.
Implements the OpenAPI contract in server/openapi.yaml using Python 3 stdlib only.
License: MIT (see ../LICENSE)
"""

from __future__ import annotations

import argparse
import hashlib
import html
import http.server
import json
import math
import re
import secrets
import sqlite3
import threading
import time
import urllib.parse
import uuid
from typing import Any

MULTIPLIER_THRESHOLDS = (0, 3, 7, 13, 21)
HANDLE_RE = re.compile(r"^[A-Za-z0-9_-]{3,16}$")
DEVICE_CODE_TTL_SEC = 600
DEVICE_POLL_INTERVAL_SEC = 3
RUN_SESSION_TTL_SEC = 3600
SESSION_TTL_SEC = 30 * 24 * 3600


def normalize_user_code(raw: str) -> str:
    """Normalize a 6-character pairing code (accepting optional hyphen/spaces)."""
    cleaned = re.sub(r"[^A-Z0-9-]", "", str(raw or "").strip().upper())
    if "-" not in cleaned and re.fullmatch(r"[A-Z0-9]{6}", cleaned):
        return f"{cleaned[:3]}-{cleaned[3:]}"
    return cleaned


def compute_multiplier(combo_after_match: int) -> int:
    for idx in range(len(MULTIPLIER_THRESHOLDS) - 1, -1, -1):
        if combo_after_match >= MULTIPLIER_THRESHOLDS[idx]:
            return idx + 1
    return 1


def compute_score_upper_bound(matches: int, focus_matches: int) -> int:
    """Compute the maximum possible score for (matches, focus_matches) given MULTIPLIER_THRESHOLDS."""
    if matches <= 0:
        return 0
    focus = max(0, min(focus_matches, matches))
    mults = [compute_multiplier(k) for k in range(1, matches + 1)]
    mults.sort(reverse=True)
    total = 0
    for idx, mult in enumerate(mults):
        base = 20 if idx < focus else 10
        total += base * mult
    return total


def compute_run_digest(
    run_id: str,
    nonce: str,
    score: int,
    max_combo: int,
    bars_survived: int,
    matches: int,
    focus_matches: int,
    mismatches: int,
    duration_sec: float,
) -> str:
    duration_tenths = round(float(duration_sec) * 10.0)
    canonical = (
        f"{run_id}:{nonce}:{score}:{max_combo}:{bars_survived}:"
        f"{matches}:{focus_matches}:{mismatches}:{duration_tenths}"
    )
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def _is_int(val: Any) -> bool:
    return isinstance(val, int) and not isinstance(val, bool)


def validate_run_submission(
    payload: dict[str, Any],
    expected_nonce: str,
    wall_elapsed_sec: float,
) -> tuple[bool, str]:
    """Validate run telemetry and cryptographic binding against game physics & multiplier ceilings."""
    required = (
        "run_id",
        "nonce",
        "score",
        "max_combo",
        "bars_survived",
        "matches",
        "focus_matches",
        "mismatches",
        "powerups_collected",
        "duration_sec",
        "app_version",
        "platform",
        "digest",
    )
    for field in required:
        if field not in payload:
            return False, f"missing_field:{field}"

    if str(payload["nonce"]) != expected_nonce:
        return False, "invalid_nonce"

    int_fields = (
        "score",
        "max_combo",
        "bars_survived",
        "matches",
        "focus_matches",
        "mismatches",
        "powerups_collected",
    )
    for field in int_fields:
        if not _is_int(payload[field]):
            return False, f"invalid_type:{field}"

    score = payload["score"]
    max_combo = payload["max_combo"]
    bars_survived = payload["bars_survived"]
    matches = payload["matches"]
    focus_matches = payload["focus_matches"]
    mismatches = payload["mismatches"]
    powerups_collected = payload["powerups_collected"]

    try:
        duration_sec = float(payload["duration_sec"])
    except (TypeError, ValueError):
        return False, "invalid_type:duration_sec"
    if not math.isfinite(duration_sec):
        return False, "invalid_duration"

    if not (0 <= score <= 500000):
        return False, "score_out_of_range"
    if not (0 <= matches <= 10000):
        return False, "matches_out_of_range"
    if not (0 <= focus_matches <= matches):
        return False, "focus_exceeds_matches"
    if not (0 <= max_combo <= matches):
        return False, "max_combo_exceeds_matches"
    if not (0 <= mismatches <= 2000):
        return False, "mismatches_out_of_range"
    if not (0 <= powerups_collected <= 500):
        return False, "powerups_out_of_range"
    if not (0 <= bars_survived <= 5000):
        return False, "bars_out_of_range"
    if not (0.0 <= duration_sec <= 3600.0):
        return False, "duration_out_of_range"

    if score > 0 and (matches < 1 or duration_sec < 2.0):
        return False, "positive_score_requires_matches_and_duration"

    if wall_elapsed_sec < (duration_sec - 2.5):
        return False, "wall_clock_too_short"

    lower_bound = (matches - focus_matches) * 10 + focus_matches * 20
    upper_bound = compute_score_upper_bound(matches, focus_matches)
    if score < lower_bound or score > upper_bound:
        return False, "score_outside_multiplier_bounds"

    total_hits = matches + mismatches
    max_hits_by_bars = max(12, math.ceil(bars_survived * 8.5) + 10)
    if total_hits > max_hits_by_bars:
        return False, "hits_exceed_bars_ceiling"

    max_hits_by_time = max(12, math.ceil(duration_sec * 6.5) + 10)
    if total_hits > max_hits_by_time:
        return False, "hits_exceed_time_ceiling"

    max_bars_by_time = math.ceil(duration_sec * 0.85) + 4
    if bars_survived > max_bars_by_time:
        return False, "bars_exceed_time_ceiling"

    expected_digest = compute_run_digest(
        str(payload["run_id"]),
        str(payload["nonce"]),
        score,
        max_combo,
        bars_survived,
        matches,
        focus_matches,
        mismatches,
        duration_sec,
    )
    if str(payload["digest"]).lower() != expected_digest:
        return False, "invalid_digest"

    return True, "ok"


class ScoreStore:
    def __init__(self, db_path: str = ":memory:") -> None:
        self.lock = threading.Lock()
        self.conn = sqlite3.connect(db_path, check_same_thread=False)
        self.conn.row_factory = sqlite3.Row
        self._init_schema()

    def _init_schema(self) -> None:
        with self.lock:
            self.conn.executescript(
                """
                PRAGMA foreign_keys = ON;
                CREATE TABLE IF NOT EXISTS players (
                    id TEXT PRIMARY KEY,
                    idp_provider TEXT NOT NULL,
                    idp_subject TEXT NOT NULL,
                    handle TEXT NOT NULL,
                    best_score INTEGER NOT NULL DEFAULT 0,
                    best_max_combo INTEGER NOT NULL DEFAULT 0,
                    best_app_version TEXT NOT NULL DEFAULT '',
                    best_achieved_at REAL,
                    banned INTEGER NOT NULL DEFAULT 0,
                    created_at REAL NOT NULL,
                    updated_at REAL NOT NULL,
                    UNIQUE (idp_provider, idp_subject)
                );
                CREATE UNIQUE INDEX IF NOT EXISTS idx_players_handle_lower
                    ON players (LOWER(handle));
                CREATE TABLE IF NOT EXISTS sessions (
                    token_hash TEXT PRIMARY KEY,
                    player_id TEXT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
                    platform TEXT NOT NULL,
                    app_version TEXT NOT NULL,
                    created_at REAL NOT NULL,
                    expires_at REAL NOT NULL,
                    revoked_at REAL
                );
                CREATE TABLE IF NOT EXISTS device_codes (
                    device_code_hash TEXT PRIMARY KEY,
                    user_code TEXT NOT NULL UNIQUE,
                    status TEXT NOT NULL,
                    player_id TEXT REFERENCES players(id) ON DELETE CASCADE,
                    pickup_token TEXT,
                    platform TEXT NOT NULL,
                    app_version TEXT NOT NULL,
                    created_at REAL NOT NULL,
                    expires_at REAL NOT NULL,
                    last_poll_at REAL NOT NULL DEFAULT 0
                );
                CREATE TABLE IF NOT EXISTS run_sessions (
                    run_id TEXT PRIMARY KEY,
                    player_id TEXT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
                    nonce TEXT NOT NULL,
                    app_version TEXT NOT NULL,
                    platform TEXT NOT NULL,
                    arch TEXT NOT NULL DEFAULT '',
                    started_at REAL NOT NULL,
                    expires_at REAL NOT NULL,
                    consumed INTEGER NOT NULL DEFAULT 0,
                    consumed_at REAL
                );
                CREATE TABLE IF NOT EXISTS scores (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    run_id TEXT NOT NULL UNIQUE REFERENCES run_sessions(run_id),
                    player_id TEXT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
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
                    submitted_at REAL NOT NULL
                );
                CREATE TABLE IF NOT EXISTS audit_rejections (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    player_id TEXT,
                    run_id TEXT,
                    reason TEXT NOT NULL,
                    payload TEXT NOT NULL,
                    created_at REAL NOT NULL
                );
                CREATE TABLE IF NOT EXISTS feedback_reports (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    player_id TEXT NOT NULL REFERENCES players(id) ON DELETE CASCADE,
                    category TEXT NOT NULL,
                    title TEXT NOT NULL,
                    message TEXT NOT NULL,
                    diagnostics TEXT NOT NULL DEFAULT '',
                    app_version TEXT NOT NULL DEFAULT '',
                    platform TEXT NOT NULL DEFAULT '',
                    created_at REAL NOT NULL
                );
                """
            )
            self.conn.commit()

    @staticmethod
    def _hash_token(raw: str) -> str:
        return hashlib.sha256(raw.encode("utf-8")).hexdigest()

    @staticmethod
    def _gen_user_code() -> str:
        alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        part1 = "".join(secrets.choice(alphabet) for _ in range(3))
        part2 = "".join(secrets.choice(alphabet) for _ in range(3))
        return f"{part1}-{part2}"

    def create_device_code(self, base_url: str, platform: str, app_version: str) -> dict[str, Any]:
        now = time.time()
        device_code = secrets.token_urlsafe(32)
        code_hash = self._hash_token(device_code)
        with self.lock:
            user_code = self._gen_user_code()
            while self.conn.execute(
                "SELECT 1 FROM device_codes WHERE user_code = ?", (user_code,)
            ).fetchone():
                user_code = self._gen_user_code()
            self.conn.execute(
                """
                INSERT INTO device_codes
                (device_code_hash, user_code, status, platform, app_version, created_at, expires_at)
                VALUES (?, ?, 'pending', ?, ?, ?, ?)
                """,
                (code_hash, user_code, platform, app_version, now, now + DEVICE_CODE_TTL_SEC),
            )
            self.conn.commit()
        verify_uri = f"{base_url}/pair"
        return {
            "device_code": device_code,
            "user_code": user_code,
            "verification_uri": verify_uri,
            "verification_uri_complete": f"{base_url}/auth/verify?code={urllib.parse.quote(user_code)}",
            "expires_in": DEVICE_CODE_TTL_SEC,
            "interval": DEVICE_POLL_INTERVAL_SEC,
        }

    def approve_device_code(
        self,
        user_code: str,
        handle: str,
        decision: str = "approve",
        idp_provider: str = "nekrodomos_mock",
        idp_subject: str | None = None,
    ) -> tuple[int, str]:
        user_code = normalize_user_code(user_code)
        now = time.time()
        with self.lock:
            row = self.conn.execute(
                "SELECT * FROM device_codes WHERE user_code = ?", (user_code,)
            ).fetchone()
            if not row:
                return 404, "unknown_code"
            if row["expires_at"] < now:
                self.conn.execute(
                    "UPDATE device_codes SET status = 'expired' WHERE device_code_hash = ?",
                    (row["device_code_hash"],),
                )
                self.conn.commit()
                return 410, "expired_token"
            if row["status"] != "pending":
                return 409, f"already_{row['status']}"
            if decision == "deny":
                self.conn.execute(
                    "UPDATE device_codes SET status = 'denied' WHERE device_code_hash = ?",
                    (row["device_code_hash"],),
                )
                self.conn.commit()
                return 200, "denied"

            if not HANDLE_RE.match(handle):
                return 400, "invalid_handle"

            subject = idp_subject or f"mock:{handle.lower()}"
            player = self.conn.execute(
                "SELECT * FROM players WHERE idp_provider = ? AND idp_subject = ?",
                (idp_provider, subject),
            ).fetchone()
            if player:
                player_id = player["id"]
                existing_handle = self.conn.execute(
                    "SELECT id FROM players WHERE LOWER(handle) = LOWER(?) AND id != ?",
                    (handle, player_id),
                ).fetchone()
                if existing_handle:
                    return 409, "handle_taken"
                self.conn.execute(
                    "UPDATE players SET handle = ?, updated_at = ? WHERE id = ?",
                    (handle, now, player_id),
                )
            else:
                existing_handle = self.conn.execute(
                    "SELECT id FROM players WHERE LOWER(handle) = LOWER(?)", (handle,)
                ).fetchone()
                if existing_handle:
                    return 409, "handle_taken"
                player_id = str(uuid.uuid4())
                self.conn.execute(
                    """
                    INSERT INTO players (id, idp_provider, idp_subject, handle, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (player_id, idp_provider, subject, handle, now, now),
                )

            raw_token = f"hx_{secrets.token_urlsafe(32)}"
            token_hash = self._hash_token(raw_token)
            self.conn.execute(
                """
                INSERT INTO sessions (token_hash, player_id, platform, app_version, created_at, expires_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (token_hash, player_id, row["platform"], row["app_version"], now, now + SESSION_TTL_SEC),
            )
            self.conn.execute(
                """
                UPDATE device_codes
                SET status = 'approved', player_id = ?, pickup_token = ?
                WHERE device_code_hash = ?
                """,
                (player_id, raw_token, row["device_code_hash"]),
            )
            self.conn.commit()
            return 200, "approved"

    def poll_device_token(self, device_code: str) -> tuple[int, dict[str, Any]]:
        now = time.time()
        code_hash = self._hash_token(device_code)
        with self.lock:
            row = self.conn.execute(
                "SELECT * FROM device_codes WHERE device_code_hash = ?", (code_hash,)
            ).fetchone()
            if not row:
                return 404, {"status": "invalid_code"}
            if row["expires_at"] < now:
                self.conn.execute(
                    "UPDATE device_codes SET status = 'expired' WHERE device_code_hash = ?",
                    (code_hash,),
                )
                self.conn.commit()
                return 410, {"status": "expired_token"}
            if row["status"] == "denied":
                return 403, {"status": "access_denied"}
            if row["status"] == "consumed":
                return 410, {"status": "expired_token"}
            if row["status"] == "pending":
                if (now - row["last_poll_at"]) < 0.4:
                    return 429, {"status": "slow_down"}
                self.conn.execute(
                    "UPDATE device_codes SET last_poll_at = ? WHERE device_code_hash = ?",
                    (now, code_hash),
                )
                self.conn.commit()
                return 202, {"status": "authorization_pending"}
            if row["status"] == "approved":
                player = self.conn.execute(
                    "SELECT id, handle FROM players WHERE id = ?", (row["player_id"],)
                ).fetchone()
                raw_token = row["pickup_token"]
                self.conn.execute(
                    "UPDATE device_codes SET status = 'consumed', pickup_token = NULL WHERE device_code_hash = ?",
                    (code_hash,),
                )
                self.conn.commit()
                return 200, {
                    "status": "approved",
                    "access_token": raw_token,
                    "expires_at": time.strftime(
                        "%Y-%m-%dT%H:%M:%SZ", time.gmtime(now + SESSION_TTL_SEC)
                    ),
                    "player": {"id": player["id"], "handle": player["handle"]},
                }
            return 410, {"status": "expired_token"}

    def authenticate_bearer(self, auth_header: str) -> sqlite3.Row | None:
        if not auth_header or not auth_header.startswith("Bearer "):
            return None
        token = auth_header[7:].strip()
        if not token:
            return None
        token_hash = self._hash_token(token)
        now = time.time()
        with self.lock:
            row = self.conn.execute(
                """
                SELECT p.*, s.token_hash
                FROM sessions s
                JOIN players p ON p.id = s.player_id
                WHERE s.token_hash = ? AND s.revoked_at IS NULL AND s.expires_at > ? AND p.banned = 0
                """,
                (token_hash, now),
            ).fetchone()
            return row

    def revoke_bearer(self, auth_header: str) -> bool:
        if not auth_header or not auth_header.startswith("Bearer "):
            return False
        token_hash = self._hash_token(auth_header[7:].strip())
        now = time.time()
        with self.lock:
            cur = self.conn.execute(
                "UPDATE sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL",
                (now, token_hash),
            )
            self.conn.commit()
            return cur.rowcount > 0

    def get_player_rank(self, player_id: str) -> tuple[int, int]:
        with self.lock:
            total = self.conn.execute(
                "SELECT COUNT(*) AS c FROM players WHERE banned = 0 AND best_score > 0"
            ).fetchone()["c"]
            p = self.conn.execute(
                "SELECT best_score, best_achieved_at FROM players WHERE id = ? AND banned = 0",
                (player_id,),
            ).fetchone()
            if not p or p["best_score"] <= 0:
                return 0, total
            better = self.conn.execute(
                """
                SELECT COUNT(*) AS c FROM players
                WHERE banned = 0 AND best_score > 0
                  AND (best_score > ? OR (best_score = ? AND best_achieved_at < ?))
                """,
                (p["best_score"], p["best_score"], p["best_achieved_at"]),
            ).fetchone()["c"]
            return int(better) + 1, int(total)

    def start_run(self, player_id: str, app_version: str, platform: str, arch: str) -> dict[str, Any]:
        now = time.time()
        run_id = str(uuid.uuid4())
        nonce = secrets.token_hex(16)
        with self.lock:
            self.conn.execute(
                """
                INSERT INTO run_sessions
                (run_id, player_id, nonce, app_version, platform, arch, started_at, expires_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (run_id, player_id, nonce, app_version, platform, arch, now, now + RUN_SESSION_TTL_SEC),
            )
            self.conn.commit()
        return {
            "run_id": run_id,
            "nonce": nonce,
            "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)),
            "expires_in": RUN_SESSION_TTL_SEC,
        }

    def submit_run(self, player_id: str, payload: dict[str, Any]) -> tuple[int, dict[str, Any]]:
        now = time.time()
        run_id = str(payload.get("run_id", ""))
        with self.lock:
            run = self.conn.execute(
                "SELECT * FROM run_sessions WHERE run_id = ? AND player_id = ?",
                (run_id, player_id),
            ).fetchone()
            if not run:
                self._log_rejection_locked(player_id, run_id, "unknown_run_session", payload, now)
                return 422, {"accepted": False, "reason": "unknown_run_session"}
            if run["consumed"]:
                return 409, {"accepted": False, "reason": "run_already_consumed"}
            if run["expires_at"] < now:
                return 422, {"accepted": False, "reason": "run_session_expired"}

            wall_elapsed = max(0.0, now - float(run["started_at"]))
            ok, reason = validate_run_submission(payload, run["nonce"], wall_elapsed)
            if not ok:
                self._log_rejection_locked(player_id, run_id, reason, payload, now)
                return 422, {"accepted": False, "reason": reason}

            self.conn.execute(
                "UPDATE run_sessions SET consumed = 1, consumed_at = ? WHERE run_id = ?",
                (now, run_id),
            )
            self.conn.execute(
                """
                INSERT INTO scores
                (run_id, player_id, score, max_combo, bars_survived, matches, focus_matches,
                 mismatches, powerups_collected, duration_sec, wall_elapsed_sec, app_version, platform, submitted_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    run_id,
                    player_id,
                    payload["score"],
                    payload["max_combo"],
                    payload["bars_survived"],
                    payload["matches"],
                    payload["focus_matches"],
                    payload["mismatches"],
                    payload["powerups_collected"],
                    float(payload["duration_sec"]),
                    wall_elapsed,
                    str(payload["app_version"]),
                    str(payload["platform"]),
                    now,
                ),
            )
            player = self.conn.execute(
                "SELECT best_score FROM players WHERE id = ?", (player_id,)
            ).fetchone()
            is_new_best = payload["score"] > int(player["best_score"])
            if is_new_best:
                self.conn.execute(
                    """
                    UPDATE players
                    SET best_score = ?, best_max_combo = ?, best_app_version = ?, best_achieved_at = ?, updated_at = ?
                    WHERE id = ?
                    """,
                    (
                        payload["score"],
                        payload["max_combo"],
                        str(payload["app_version"]),
                        now,
                        now,
                        player_id,
                    ),
                )
            self.conn.commit()
            global_best = self.conn.execute(
                "SELECT best_score FROM players WHERE id = ?", (player_id,)
            ).fetchone()["best_score"]

        rank, total_players = self.get_player_rank(player_id)
        return 200, {
            "accepted": True,
            "is_new_best": is_new_best,
            "global_best": int(global_best),
            "rank": rank,
            "total_players": total_players,
        }

    def _log_rejection_locked(
        self, player_id: str, run_id: str, reason: str, payload: dict[str, Any], now: float
    ) -> None:
        self.conn.execute(
            "INSERT INTO audit_rejections (player_id, run_id, reason, payload, created_at) VALUES (?, ?, ?, ?, ?)",
            (player_id, run_id, reason, json.dumps(payload), now),
        )
        self.conn.commit()

    def get_leaderboard(self, limit: int, viewer_id: str | None) -> dict[str, Any]:
        clamped = max(1, min(50, limit))
        with self.lock:
            rows = self.conn.execute(
                """
                SELECT handle, best_score, best_max_combo, best_app_version, best_achieved_at
                FROM players
                WHERE banned = 0 AND best_score > 0
                ORDER BY best_score DESC, best_achieved_at ASC
                LIMIT ?
                """,
                (clamped,),
            ).fetchall()
            total = self.conn.execute(
                "SELECT COUNT(*) AS c FROM players WHERE banned = 0 AND best_score > 0"
            ).fetchone()["c"]
        entries = []
        for idx, r in enumerate(rows, start=1):
            entries.append(
                {
                    "rank": idx,
                    "handle": r["handle"],
                    "score": int(r["best_score"]),
                    "max_combo": int(r["best_max_combo"]),
                    "app_version": r["best_app_version"],
                    "achieved_at": time.strftime(
                        "%Y-%m-%dT%H:%M:%SZ", time.gmtime(float(r["best_achieved_at"] or 0))
                    ),
                }
            )
        me_entry = None
        if viewer_id:
            rank, _ = self.get_player_rank(viewer_id)
            with self.lock:
                p = self.conn.execute(
                    "SELECT handle, best_score, best_max_combo FROM players WHERE id = ?",
                    (viewer_id,),
                ).fetchone()
            if p:
                me_entry = {
                    "rank": rank,
                    "handle": p["handle"],
                    "score": int(p["best_score"]),
                    "max_combo": int(p["best_max_combo"]),
                }
        return {"entries": entries, "total_players": int(total), "me": me_entry}

    def create_feedback(self, player_id: str, payload: dict[str, Any]) -> tuple[int, dict[str, Any]]:
        category = str(payload.get("category", "")).strip().lower()
        if category not in ("bug", "feedback"):
            return 400, {"error": "invalid_category"}
        title = re.sub(r"[\r\n\t]+", " ", str(payload.get("title", ""))).strip()
        if not (4 <= len(title) <= 100):
            return 400, {"error": "invalid_title"}
        message = str(payload.get("message", "")).replace("\r\n", "\n").strip()
        if not (10 <= len(message) <= 2000):
            return 400, {"error": "invalid_message"}
        diagnostics = str(payload.get("diagnostics", "")).strip()[:2000]
        app_version = str(payload.get("app_version", "unknown")).strip()[:32]
        platform = str(payload.get("platform", "unknown")).strip()[:32]
        now = time.time()
        with self.lock:
            cur = self.conn.execute(
                """
                INSERT INTO feedback_reports
                (player_id, category, title, message, diagnostics, app_version, platform, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (player_id, category, title, message, diagnostics, app_version, platform, now),
            )
            self.conn.commit()
            issue_num = int(cur.lastrowid or 1)
        return 201, {
            "ok": True,
            "issue_number": issue_num,
            "issue_url": f"https://github.com/KasaLahtinen/Hexagon-Shooter/issues/{issue_num}",
        }


def make_handler(store: ScoreStore) -> type[http.server.BaseHTTPRequestHandler]:
    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: Any) -> None:
            return

        def _base_url(self) -> str:
            host = self.headers.get("Host") or f"127.0.0.1:{self.server.server_port}"
            return f"http://{host}"

        def _send_json(self, status: int, data: dict[str, Any]) -> None:
            raw = json.dumps(data).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _send_html(self, status: int, body: str) -> None:
            raw = body.encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _read_body_bytes(self) -> bytes:
            length = int(self.headers.get("Content-Length", "0") or "0")
            if length <= 0 or length > 65536:
                return b""
            return self.rfile.read(length)

        def _read_json(self) -> dict[str, Any]:
            raw = self._read_body_bytes()
            if not raw:
                return {}
            try:
                val = json.loads(raw.decode("utf-8"))
                return val if isinstance(val, dict) else {}
            except (ValueError, UnicodeDecodeError):
                return {}

        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            path = parsed.path
            qs = urllib.parse.parse_qs(parsed.query)

            if path == "/v1/health":
                self._send_json(200, {"ok": True, "service": "hexagon-scores", "version": "1"})
                return

            if path == "/v1/auth/me":
                player = store.authenticate_bearer(self.headers.get("Authorization", ""))
                if not player:
                    self._send_json(401, {"error": "unauthorized"})
                    return
                rank, _ = store.get_player_rank(player["id"])
                self._send_json(
                    200,
                    {
                        "player": {
                            "id": player["id"],
                            "handle": player["handle"],
                            "best_score": int(player["best_score"]),
                            "rank": rank,
                        }
                    },
                )
                return

            if path == "/v1/leaderboard":
                player = store.authenticate_bearer(self.headers.get("Authorization", ""))
                try:
                    limit = int(qs.get("limit", ["20"])[0])
                except ValueError:
                    limit = 20
                data = store.get_leaderboard(limit, player["id"] if player else None)
                self._send_json(200, data)
                return

            if path in ("/", "/pair", "/auth/verify"):
                code = html.escape(normalize_user_code(qs.get("code", [""])[0]))
                self._send_html(
                    200,
                    f"""<!doctype html><html><body style="background:#05060c;color:#eef;font-family:sans-serif;padding:24px">
                    <h2>Hexagon Shooter — Device Sign-In</h2>
                    <form method="POST" action="/auth/approve">
                      <label>Pairing Code: <input name="user_code" value="{code}" required /></label><br><br>
                      <label>Arcade Handle (3-16 chars): <input name="handle" pattern="[A-Za-z0-9_-]{{3,16}}" required /></label><br><br>
                      <button type="submit" name="decision" value="approve">Approve</button>
                      <button type="submit" name="decision" value="deny">Deny</button>
                    </form></body></html>""",
                )
                return

            self._send_json(404, {"error": "not_found"})

        def do_POST(self) -> None:
            path = urllib.parse.urlparse(self.path).path

            if path == "/v1/auth/device":
                body = self._read_json()
                res = store.create_device_code(
                    self._base_url(),
                    str(body.get("platform", "unknown")),
                    str(body.get("app_version", "unknown")),
                )
                self._send_json(200, res)
                return

            if path == "/v1/auth/token":
                body = self._read_json()
                status, res = store.poll_device_token(str(body.get("device_code", "")))
                self._send_json(status, res)
                return

            if path == "/v1/auth/logout":
                revoked = store.revoke_bearer(self.headers.get("Authorization", ""))
                self._send_json(200, {"revoked": revoked})
                return

            if path == "/auth/approve":
                ctype = self.headers.get("Content-Type", "")
                if "application/json" in ctype:
                    body = self._read_json()
                    user_code = str(body.get("user_code", ""))
                    handle = str(body.get("handle", ""))
                    decision = str(body.get("decision", "approve"))
                else:
                    raw = self._read_body_bytes().decode("utf-8", errors="replace")
                    form = urllib.parse.parse_qs(raw)
                    user_code = form.get("user_code", [""])[0]
                    handle = form.get("handle", [""])[0]
                    decision = form.get("decision", ["approve"])[0]
                status, msg = store.approve_device_code(user_code, handle, decision)
                if "application/json" in ctype:
                    self._send_json(status, {"status": msg})
                else:
                    self._send_html(status, f"<h3>{html.escape(msg)}</h3>")
                return

            if path == "/v1/runs/start":
                player = store.authenticate_bearer(self.headers.get("Authorization", ""))
                if not player:
                    self._send_json(401, {"error": "unauthorized"})
                    return
                body = self._read_json()
                res = store.start_run(
                    player["id"],
                    str(body.get("app_version", "")),
                    str(body.get("platform", "")),
                    str(body.get("arch", "")),
                )
                self._send_json(200, res)
                return

            if path == "/v1/runs/submit":
                player = store.authenticate_bearer(self.headers.get("Authorization", ""))
                if not player:
                    self._send_json(401, {"error": "unauthorized"})
                    return
                body = self._read_json()
                status, res = store.submit_run(player["id"], body)
                self._send_json(status, res)
                return

            if path == "/v1/feedback":
                player = store.authenticate_bearer(self.headers.get("Authorization", ""))
                if not player:
                    self._send_json(401, {"error": "unauthorized"})
                    return
                body = self._read_json()
                status, res = store.create_feedback(player["id"], body)
                self._send_json(status, res)
                return

            self._send_json(404, {"error": "not_found"})

    return Handler


def main() -> None:
    parser = argparse.ArgumentParser(description="Hexagon Shooter mock high-score server")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8787)
    parser.add_argument("--db", default=":memory:")
    args = parser.parse_args()

    store = ScoreStore(args.db)
    server = http.server.ThreadingHTTPServer((args.host, args.port), make_handler(store))
    print(f"Hexagon Shooter mock score server listening on http://{args.host}:{server.server_port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
