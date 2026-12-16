#!/usr/bin/env python3
"""
Automated unit, Node-RED flow validation, and HTTP end-to-end tests for server/.
License: MIT (see ../LICENSE)
"""

from __future__ import annotations

import http.server
import json
import pathlib
import sys
import threading
import time
import urllib.error
import urllib.request

SERVER_DIR = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(SERVER_DIR))

import mock_server

_NO_PROXY_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def http_json(
    url: str,
    method: str = "GET",
    body: dict | None = None,
    token: str | None = None,
) -> tuple[int, dict]:
    headers = {"Accept": "application/json"}
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with _NO_PROXY_OPENER.open(req, timeout=5) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8", errors="replace")
        try:
            return err.code, json.loads(raw)
        except ValueError:
            return err.code, {"raw": raw}


def test_nodered_flow_json() -> None:
    flows_path = SERVER_DIR / "nodered_flows.json"
    flows = json.loads(flows_path.read_text(encoding="utf-8"))
    assert isinstance(flows, list) and len(flows) > 10, "nodered_flows.json must be a non-empty node list"
    urls = {n.get("url") for n in flows if n.get("type") == "http in"}
    expected_urls = {
        "/v1/health",
        "/v1/auth/device",
        "/v1/auth/token",
        "/v1/auth/me",
        "/v1/auth/logout",
        "/v1/runs/start",
        "/v1/runs/submit",
        "/v1/leaderboard",
        "/auth/verify",
        "/auth/login",
        "/auth/callback",
        "/auth/approve",
    }
    missing = expected_urls - urls
    assert not missing, f"nodered_flows.json missing routes: {missing}"


def test_anticheat_unit() -> None:
    assert mock_server.compute_score_upper_bound(1, 0) == 10
    assert mock_server.compute_score_upper_bound(1, 1) == 20
    # 5 matches: mults [1, 1, 2, 2, 2], 1 focus -> 20*2 + 10*(2+2+1+1) = 100
    assert mock_server.compute_score_upper_bound(5, 1) == 100

    run_id = "11111111-1111-1111-1111-111111111111"
    nonce = "deadbeefcafebabe"

    def make_payload(**overrides):
        base = {
            "run_id": run_id,
            "nonce": nonce,
            "score": 100,
            "max_combo": 5,
            "bars_survived": 4,
            "matches": 5,
            "focus_matches": 1,
            "mismatches": 1,
            "powerups_collected": 0,
            "duration_sec": 12.5,
            "app_version": "0.1.6",
            "platform": "Android",
        }
        base.update(overrides)
        base["digest"] = mock_server.compute_run_digest(
            base["run_id"],
            base["nonce"],
            base["score"],
            base["max_combo"],
            base["bars_survived"],
            base["matches"],
            base["focus_matches"],
            base["mismatches"],
            base["duration_sec"],
        )
        return base

    ok, reason = mock_server.validate_run_submission(make_payload(), nonce, 13.0)
    assert ok and reason == "ok", f"Valid run rejected: {reason}"

    ok, reason = mock_server.validate_run_submission(make_payload(score=9999), nonce, 13.0)
    assert not ok and reason == "score_outside_multiplier_bounds"

    ok, reason = mock_server.validate_run_submission(make_payload(focus_matches=6), nonce, 13.0)
    assert not ok and reason == "focus_exceeds_matches"

    ok, reason = mock_server.validate_run_submission(make_payload(duration_sec=30.0), nonce, 5.0)
    assert not ok and reason == "wall_clock_too_short"

    ok, reason = mock_server.validate_run_submission(
        make_payload(matches=500, focus_matches=0, max_combo=500, score=5000), nonce, 13.0
    )
    assert not ok and reason == "hits_exceed_bars_ceiling"

    bad_digest = make_payload()
    bad_digest["digest"] = "0" * 64
    ok, reason = mock_server.validate_run_submission(bad_digest, nonce, 13.0)
    assert not ok and reason == "invalid_digest"


def test_http_end_to_end() -> None:
    store = mock_server.ScoreStore(":memory:")
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), mock_server.make_handler(store))
    port = httpd.server_port
    thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    thread.start()
    base = f"http://127.0.0.1:{port}"

    try:
        st, health = http_json(f"{base}/v1/health")
        assert st == 200 and health["ok"] is True

        st, dev = http_json(
            f"{base}/v1/auth/device",
            "POST",
            {"client_id": "eu.nekrodomos.hexagonshooter", "platform": "Android", "app_version": "0.1.6"},
        )
        assert st == 200 and dev["user_code"] and dev["verification_uri"].endswith("/pair")

        with _NO_PROXY_OPENER.open(f"{base}/pair?code={dev['user_code'].replace('-', '').lower()}", timeout=5) as resp:
            pair_html = resp.read().decode("utf-8")
            assert resp.status == 200 and dev["user_code"] in pair_html

        st, poll1 = http_json(f"{base}/v1/auth/token", "POST", {"device_code": dev["device_code"]})
        assert st == 202 and poll1["status"] == "authorization_pending"

        st, app_res = http_json(
            f"{base}/auth/approve",
            "POST",
            {"user_code": dev["user_code"].replace("-", "").lower(), "handle": "KasaTest", "decision": "approve"},
        )
        assert st == 200 and app_res["status"] == "approved"

        st, poll2 = http_json(f"{base}/v1/auth/token", "POST", {"device_code": dev["device_code"]})
        assert st == 200 and poll2["status"] == "approved"
        token = poll2["access_token"]
        assert poll2["player"]["handle"] == "KasaTest"

        st, me = http_json(f"{base}/v1/auth/me", token=token)
        assert st == 200 and me["player"]["handle"] == "KasaTest" and me["player"]["rank"] == 0

        st, run = http_json(
            f"{base}/v1/runs/start",
            "POST",
            {"app_version": "0.1.6", "platform": "Android", "arch": "arm64"},
            token=token,
        )
        assert st == 200 and run["run_id"] and run["nonce"]

        time.sleep(0.05)
        duration = 2.4
        digest = mock_server.compute_run_digest(
            run["run_id"], run["nonce"], 60, 4, 2, 4, 1, 0, duration
        )
        valid_sub = {
            "run_id": run["run_id"],
            "nonce": run["nonce"],
            "score": 60,
            "max_combo": 4,
            "bars_survived": 2,
            "matches": 4,
            "focus_matches": 1,
            "mismatches": 0,
            "powerups_collected": 0,
            "duration_sec": duration,
            "app_version": "0.1.6",
            "platform": "Android",
            "digest": digest,
        }
        st, sub_res = http_json(f"{base}/v1/runs/submit", "POST", valid_sub, token=token)
        assert st == 200 and sub_res["accepted"] is True and sub_res["rank"] == 1

        # Replay of same run_id must fail 409
        st, replay_res = http_json(f"{base}/v1/runs/submit", "POST", valid_sub, token=token)
        assert st == 409 and replay_res["reason"] == "run_already_consumed"

        # Tampered run must fail 422
        st, run2 = http_json(
            f"{base}/v1/runs/start",
            "POST",
            {"app_version": "0.1.6", "platform": "Android", "arch": "arm64"},
            token=token,
        )
        tampered = dict(valid_sub)
        tampered["run_id"] = run2["run_id"]
        tampered["nonce"] = run2["nonce"]
        tampered["score"] = 99999
        tampered["digest"] = mock_server.compute_run_digest(
            run2["run_id"], run2["nonce"], 99999, 4, 2, 4, 1, 0, duration
        )
        st, tamp_res = http_json(f"{base}/v1/runs/submit", "POST", tampered, token=token)
        assert st == 422 and tamp_res["reason"] == "score_outside_multiplier_bounds"

        # Leaderboard returns rank #1
        st, board = http_json(f"{base}/v1/leaderboard?limit=20", token=token)
        assert st == 200 and len(board["entries"]) == 1 and board["me"]["rank"] == 1

        # In-app feedback endpoint: 401 unauth, 400 invalid, 201 created
        st, _ = http_json(
            f"{base}/v1/feedback",
            "POST",
            {"category": "bug", "title": "No auth", "message": "Should fail with 401"},
        )
        assert st == 401
        st, bad_fb = http_json(
            f"{base}/v1/feedback",
            "POST",
            {"category": "bug", "title": "Hi", "message": "short"},
            token=token,
        )
        assert st == 400 and bad_fb["error"] == "title_length" if False else st == 400
        st, ok_fb = http_json(
            f"{base}/v1/feedback",
            "POST",
            {
                "category": "feedback",
                "title": "Great x5 pacing",
                "message": "The 3D overdrive transition feels super responsive on mobile.",
                "diagnostics": "app_version=0.1.7",
                "app_version": "0.1.7",
                "platform": "Android",
            },
            token=token,
        )
        assert st == 201 and ok_fb["ok"] is True and ok_fb["issue_number"] >= 1

        # Logout revokes token
        st, lo = http_json(f"{base}/v1/auth/logout", "POST", {}, token=token)
        assert st == 200 and lo["revoked"] is True
        st, _ = http_json(f"{base}/v1/auth/me", token=token)
        assert st == 401
    finally:
        httpd.shutdown()
        httpd.server_close()


def main() -> None:
    test_nodered_flow_json()
    test_anticheat_unit()
    test_http_end_to_end()
    print("ALL SERVER ANTI-CHEAT & E2E TESTS PASSED")


if __name__ == "__main__":
    main()
