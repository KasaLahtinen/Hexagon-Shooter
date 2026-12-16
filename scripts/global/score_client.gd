extends Node

## Opt-in online identity, run-session nonce binding, anti-cheat telemetry digest,
## and global leaderboard client for Hexagon Shooter (https://scores.nekrodomos.eu).
## Performs zero network requests unless the user explicitly signs in or opens the leaderboard.

signal auth_state_changed(signed_in: bool, handle: String)
signal device_flow_started(user_code: String, verification_url: String, expires_in: int)
signal device_flow_status(status: String, message: String)
signal run_session_ready(run_id: String)
signal score_submitted(accepted: bool, result: Dictionary)
signal leaderboard_loaded(ok: bool, data: Dictionary, error_msg: String)
signal feedback_submitted(ok: bool, result: Dictionary)

const DEFAULT_API_BASE_URL: String = "https://scores.nekrodomos.eu"
const ACCOUNT_PATH: String = "user://account.cfg"
const CLIENT_ID: String = "eu.nekrodomos.hexagonshooter"
const MULTIPLIER_THRESHOLDS: Array[int] = [0, 3, 7, 13, 21]
const REQUEST_TIMEOUT_SEC: float = 10.0

var _api_base_url: String = DEFAULT_API_BASE_URL
var _access_token: String = ""
var _player_id: String = ""
var _handle: String = ""
var _global_best: int = 0
var _global_rank: int = 0

var _pending_device_code: String = ""
var _pending_short_url: String = ""
var _pending_expires_at_msec: int = 0
var _poll_interval_sec: float = 3.0
var _auth_op: String = ""

var _active_run_id: String = ""
var _active_run_nonce: String = ""
var _run_op: String = ""

var _auth_http: HTTPRequest
var _run_http: HTTPRequest
var _board_http: HTTPRequest
var _feedback_http: HTTPRequest
var _poll_timer: Timer

func _ready() -> void:
	# Keep network callbacks alive while SceneTree is paused (e.g. Game Over screen).
	process_mode = Node.PROCESS_MODE_ALWAYS

	_auth_http = HTTPRequest.new()
	_auth_http.name = "AuthHTTP"
	_auth_http.timeout = REQUEST_TIMEOUT_SEC
	_auth_http.use_threads = false
	add_child(_auth_http)
	_auth_http.request_completed.connect(_on_auth_http_completed)

	_run_http = HTTPRequest.new()
	_run_http.name = "RunHTTP"
	_run_http.timeout = REQUEST_TIMEOUT_SEC
	_run_http.use_threads = false
	add_child(_run_http)
	_run_http.request_completed.connect(_on_run_http_completed)

	_board_http = HTTPRequest.new()
	_board_http.name = "BoardHTTP"
	_board_http.timeout = REQUEST_TIMEOUT_SEC
	_board_http.use_threads = false
	add_child(_board_http)
	_board_http.request_completed.connect(_on_board_http_completed)

	_feedback_http = HTTPRequest.new()
	_feedback_http.name = "FeedbackHTTP"
	_feedback_http.timeout = REQUEST_TIMEOUT_SEC
	_feedback_http.use_threads = false
	add_child(_feedback_http)
	_feedback_http.request_completed.connect(_on_feedback_http_completed)

	_poll_timer = Timer.new()
	_poll_timer.name = "DevicePollTimer"
	_poll_timer.one_shot = true
	add_child(_poll_timer)
	_poll_timer.timeout.connect(_on_poll_timer_timeout)

	_load_account()

## Returns true when an authenticated Nekrodomos.EU session token is stored locally.
func is_signed_in() -> bool:
	return not _access_token.is_empty() and not _handle.is_empty()

## Returns the signed-in player's arcade handle, or empty string if signed out.
func get_handle() -> String:
	return _handle

## Returns the last known verified global best score for the signed-in player.
func get_global_best() -> int:
	return _global_best

## Returns the last known global rank (0 if unranked or signed out).
func get_global_rank() -> int:
	return _global_rank

## Returns the configured high-score API base URL without a trailing slash.
func get_api_base_url() -> String:
	return _api_base_url

## Updates and persists the high-score API base URL (must begin with http:// or https://).
func set_api_base_url(url: String) -> void:
	var cleaned: String = url.strip_edges().rstrip("/")
	if cleaned.begins_with("http://") or cleaned.begins_with("https://"):
		_api_base_url = cleaned
		_save_account()

## Returns true on native Android/Desktop builds; false on the WebAssembly preview.
func is_online_auth_supported() -> bool:
	return not OS.has_feature("web")

## Initiates RFC 8628 browser device-code sign-in against scores.nekrodomos.eu.
func start_device_sign_in() -> void:
	cancel_device_sign_in()
	if not is_online_auth_supported():
		device_flow_status.emit("unsupported", "SIGN IN AVAILABLE ON ANDROID & DESKTOP APP")
		return
	_auth_http.cancel_request()
	_auth_op = "device"
	device_flow_status.emit("requesting", "REQUESTING PAIRING CODE...")
	var payload := {
		"client_id": CLIENT_ID,
		"platform": OS.get_name(),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "0.1.6")),
	}
	var err: Error = _auth_http.request(
		_api_base_url + "/v1/auth/device",
		PackedStringArray(["Content-Type: application/json", "Accept: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_auth_op = ""
		device_flow_status.emit("error", "COULD NOT REACH SERVER")

## Cancels any pending device-code polling flow.
func cancel_device_sign_in() -> void:
	if _poll_timer and not _poll_timer.is_stopped():
		_poll_timer.stop()
	_pending_device_code = ""
	_pending_short_url = ""
	_pending_expires_at_msec = 0
	if _auth_op == "device" or _auth_op == "token":
		_auth_http.cancel_request()
		_auth_op = ""

## Returns the short pairing URL (without scheme) for cross-device sign-in.
func get_pending_short_url() -> String:
	if not _pending_short_url.is_empty():
		return _pending_short_url
	return _api_base_url.replace("https://", "").replace("http://", "") + "/pair"

## Returns remaining seconds before the active pairing code expires.
func get_pending_remaining_sec() -> int:
	if _pending_device_code.is_empty() or _pending_expires_at_msec <= 0:
		return 0
	return maxi(0, int(ceil(float(_pending_expires_at_msec - Time.get_ticks_msec()) / 1000.0)))

## Revokes the current session (best-effort) and clears local credentials immediately.
func sign_out() -> void:
	cancel_device_sign_in()
	var old_token: String = _access_token
	_access_token = ""
	_player_id = ""
	_handle = ""
	_global_best = 0
	_global_rank = 0
	_active_run_id = ""
	_active_run_nonce = ""
	_save_account()
	auth_state_changed.emit(false, "")
	if not old_token.is_empty():
		_auth_http.cancel_request()
		_auth_op = "logout"
		_auth_http.request(
			_api_base_url + "/v1/auth/logout",
			PackedStringArray(["Authorization: Bearer " + old_token, "Content-Type: application/json"]),
			HTTPClient.METHOD_POST,
			"{}"
		)

## Requests a single-use server run session (run_id + nonce) when signed in.
func start_run_session() -> void:
	_active_run_id = ""
	_active_run_nonce = ""
	if not is_signed_in():
		return
	_run_http.cancel_request()
	_run_op = "start"
	var payload := {
		"app_version": str(ProjectSettings.get_setting("application/config/version", "0.1.6")),
		"platform": OS.get_name(),
		"arch": Engine.get_architecture_name(),
	}
	var err: Error = _run_http.request(
		_api_base_url + "/v1/runs/start",
		_auth_json_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_run_op = ""

## Returns true when an unconsumed server run_id + nonce is active for the current run.
func has_active_run_session() -> bool:
	return not _active_run_id.is_empty() and not _active_run_nonce.is_empty()

## Submits finished run telemetry + SHA-256 digest using the active run session.
func submit_run(telemetry: Dictionary) -> void:
	if not is_signed_in():
		return
	if not has_active_run_session():
		score_submitted.emit(false, {"reason": "offline_no_session"})
		return
	var local_err: String = validate_telemetry_locally(telemetry)
	if not local_err.is_empty():
		score_submitted.emit(false, {"reason": local_err})
		return
	var payload: Dictionary = build_submit_payload(_active_run_id, _active_run_nonce, telemetry)
	_active_run_id = ""
	_active_run_nonce = ""
	_run_http.cancel_request()
	_run_op = "submit"
	var err: Error = _run_http.request(
		_api_base_url + "/v1/runs/submit",
		_auth_json_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		_run_op = ""
		score_submitted.emit(false, {"reason": "network_error"})

## Fetches the global all-time top leaderboard (attaches Bearer token only if signed in).
func fetch_leaderboard(limit: int = 20) -> void:
	var clamped: int = clampi(limit, 1, 50)
	_board_http.cancel_request()
	var headers := PackedStringArray(["Accept: application/json"])
	if is_signed_in():
		headers.append("Authorization: Bearer " + _access_token)
	var err: Error = _board_http.request(
		"%s/v1/leaderboard?limit=%d" % [_api_base_url, clamped],
		headers,
		HTTPClient.METHOD_GET
	)
	if err != OK:
		leaderboard_loaded.emit(false, {}, "COULD NOT REACH SERVER")

## Validates in-app bug report / gameplay feedback fields before sending.
static func validate_feedback_locally(category: String, title: String, message: String) -> String:
	var cat: String = category.strip_edges().to_lower()
	if cat != "bug" and cat != "feedback":
		return "invalid_category"
	var t: String = title.strip_edges()
	if t.length() < 4 or t.length() > 100:
		return "title_length"
	var m: String = message.strip_edges()
	if m.length() < 10 or m.length() > 2000:
		return "message_length"
	return ""

## Submits an authenticated in-app bug report or gameplay feedback entry to /v1/feedback.
func submit_feedback(category: String, title: String, message: String, diagnostics: String = "") -> void:
	if not is_signed_in():
		feedback_submitted.emit(false, {"reason": "not_signed_in"})
		return
	var local_err: String = validate_feedback_locally(category, title, message)
	if not local_err.is_empty():
		feedback_submitted.emit(false, {"reason": local_err})
		return
	_feedback_http.cancel_request()
	var payload := {
		"category": category.strip_edges().to_lower(),
		"title": title.strip_edges(),
		"message": message.strip_edges(),
		"diagnostics": diagnostics.strip_edges(),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "0.1.7")),
		"platform": OS.get_name(),
	}
	var err: Error = _feedback_http.request(
		_api_base_url + "/v1/feedback",
		_auth_json_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(payload)
	)
	if err != OK:
		feedback_submitted.emit(false, {"reason": "network_error"})

## Computes the maximum achievable score for (matches, focus_matches) using MULTIPLIER_THRESHOLDS.
static func compute_score_upper_bound(matches: int, focus_matches: int) -> int:
	if matches <= 0:
		return 0
	var focus: int = clampi(focus_matches, 0, matches)
	var mults: Array[int] = []
	mults.resize(matches)
	for k in range(1, matches + 1):
		var mult: int = 1
		for idx in range(MULTIPLIER_THRESHOLDS.size() - 1, -1, -1):
			if k >= MULTIPLIER_THRESHOLDS[idx]:
				mult = idx + 1
				break
		mults[k - 1] = mult
	mults.sort()
	mults.reverse()
	var total: int = 0
	for i in range(matches):
		var base_pts: int = 20 if i < focus else 10
		total += base_pts * mults[i]
	return total

## Computes canonical SHA-256 digest binding run_id, nonce, and gameplay telemetry.
static func compute_run_digest(
	run_id: String,
	nonce: String,
	score: int,
	max_combo: int,
	bars_survived: int,
	matches: int,
	focus_matches: int,
	mismatches: int,
	duration_sec: float
) -> String:
	var duration_tenths: int = int(round(duration_sec * 10.0))
	var canonical: String = "%s:%s:%d:%d:%d:%d:%d:%d:%d" % [
		run_id, nonce, score, max_combo, bars_survived,
		matches, focus_matches, mismatches, duration_tenths
	]
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(canonical.to_utf8_buffer())
	return ctx.finish().hex_encode()

## Performs client-side sanity validation mirroring server/mock_server.py rules.
static func validate_telemetry_locally(telemetry: Dictionary) -> String:
	var score: int = int(telemetry.get("score", -1))
	var max_combo: int = int(telemetry.get("max_combo", -1))
	var bars_survived: int = int(telemetry.get("bars_survived", -1))
	var matches: int = int(telemetry.get("matches", -1))
	var focus_matches: int = int(telemetry.get("focus_matches", -1))
	var mismatches: int = int(telemetry.get("mismatches", -1))
	var powerups: int = int(telemetry.get("powerups_collected", -1))
	var duration_sec: float = float(telemetry.get("duration_sec", -1.0))

	if score < 0 or score > 500000:
		return "score_out_of_range"
	if matches < 0 or matches > 10000:
		return "matches_out_of_range"
	if focus_matches < 0 or focus_matches > matches:
		return "focus_exceeds_matches"
	if max_combo < 0 or max_combo > matches:
		return "max_combo_exceeds_matches"
	if mismatches < 0 or mismatches > 2000:
		return "mismatches_out_of_range"
	if powerups < 0 or powerups > 500:
		return "powerups_out_of_range"
	if bars_survived < 0 or bars_survived > 5000:
		return "bars_out_of_range"
	if duration_sec < 0.0 or duration_sec > 3600.0:
		return "duration_out_of_range"
	if score > 0 and (matches < 1 or duration_sec < 2.0):
		return "positive_score_requires_matches_and_duration"

	var lower: int = (matches - focus_matches) * 10 + focus_matches * 20
	var upper: int = compute_score_upper_bound(matches, focus_matches)
	if score < lower or score > upper:
		return "score_outside_multiplier_bounds"

	var total_hits: int = matches + mismatches
	if total_hits > maxi(12, int(ceil(float(bars_survived) * 8.5)) + 10):
		return "hits_exceed_bars_ceiling"
	if total_hits > maxi(12, int(ceil(duration_sec * 6.5)) + 10):
		return "hits_exceed_time_ceiling"
	if bars_survived > int(ceil(duration_sec * 0.85)) + 4:
		return "bars_exceed_time_ceiling"
	return ""

## Builds the signed run submission payload dictionary for /v1/runs/submit.
func build_submit_payload(run_id: String, nonce: String, telemetry: Dictionary) -> Dictionary:
	var score: int = int(telemetry.get("score", 0))
	var max_combo: int = int(telemetry.get("max_combo", 0))
	var bars_survived: int = int(telemetry.get("bars_survived", 0))
	var matches: int = int(telemetry.get("matches", 0))
	var focus_matches: int = int(telemetry.get("focus_matches", 0))
	var mismatches: int = int(telemetry.get("mismatches", 0))
	var powerups: int = int(telemetry.get("powerups_collected", 0))
	var duration_sec: float = float(telemetry.get("duration_sec", 0.0))
	var digest: String = compute_run_digest(
		run_id, nonce, score, max_combo, bars_survived,
		matches, focus_matches, mismatches, duration_sec
	)
	return {
		"run_id": run_id,
		"nonce": nonce,
		"score": score,
		"max_combo": max_combo,
		"bars_survived": bars_survived,
		"matches": matches,
		"focus_matches": focus_matches,
		"mismatches": mismatches,
		"powerups_collected": powerups,
		"duration_sec": snappedf(duration_sec, 0.1),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "0.1.6")),
		"platform": OS.get_name(),
		"digest": digest,
	}

## Normalizes a parsed /v1/leaderboard JSON dictionary into typed fields.
static func parse_leaderboard_response(data: Dictionary) -> Dictionary:
	var raw_entries: Array = data.get("entries", []) if data.get("entries", []) is Array else []
	var entries: Array[Dictionary] = []
	for item in raw_entries:
		if item is Dictionary:
			entries.append({
				"rank": int(item.get("rank", 0)),
				"handle": str(item.get("handle", "")),
				"score": int(item.get("score", 0)),
				"max_combo": int(item.get("max_combo", 0)),
				"app_version": str(item.get("app_version", "")),
			})
	var me_val = data.get("me", null)
	var me_dict: Dictionary = me_val if me_val is Dictionary else {}
	return {
		"entries": entries,
		"total_players": int(data.get("total_players", entries.size())),
		"me": me_dict,
	}

func _auth_json_headers() -> PackedStringArray:
	return PackedStringArray([
		"Authorization: Bearer " + _access_token,
		"Content-Type: application/json",
		"Accept: application/json",
	])

func _on_poll_timer_timeout() -> void:
	if _pending_device_code.is_empty():
		return
	_auth_op = "token"
	var err: Error = _auth_http.request(
		_api_base_url + "/v1/auth/token",
		PackedStringArray(["Content-Type: application/json", "Accept: application/json"]),
		HTTPClient.METHOD_POST,
		JSON.stringify({"device_code": _pending_device_code})
	)
	if err != OK:
		_poll_timer.start(_poll_interval_sec)

func _on_auth_http_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var op: String = _auth_op
	_auth_op = ""
	if op == "logout" or op.is_empty():
		return
	var data: Dictionary = _parse_json_dict(body)
	if result != HTTPRequest.RESULT_SUCCESS:
		if op == "token" and not _pending_device_code.is_empty():
			_poll_timer.start(_poll_interval_sec)
		else:
			device_flow_status.emit("error", "NETWORK ERROR (%d)" % result)
		return

	if op == "device":
		if code == 200 and data.has("device_code") and data.has("user_code"):
			_pending_device_code = str(data["device_code"])
			_poll_interval_sec = maxf(1.0, float(data.get("interval", 3)))
			var short_uri: String = str(data.get("verification_uri", _api_base_url + "/pair"))
			_pending_short_url = short_uri.replace("https://", "").replace("http://", "")
			var verify_url: String = str(data.get("verification_uri_complete", _api_base_url + "/auth/verify"))
			var user_code: String = str(data["user_code"])
			var expires_in: int = int(data.get("expires_in", 600))
			_pending_expires_at_msec = Time.get_ticks_msec() + expires_in * 1000
			device_flow_started.emit(user_code, verify_url, expires_in)
			device_flow_status.emit("pending", "WAITING FOR APPROVAL...")
			_poll_timer.start(_poll_interval_sec)
		else:
			device_flow_status.emit("error", "SIGN-IN UNAVAILABLE (HTTP %d)" % code)
	elif op == "token":
		if code == 200 and str(data.get("status", "")) == "approved":
			_pending_device_code = ""
			_pending_short_url = ""
			_pending_expires_at_msec = 0
			_access_token = str(data.get("access_token", ""))
			var player: Dictionary = data.get("player", {}) if data.get("player", {}) is Dictionary else {}
			_player_id = str(player.get("id", ""))
			_handle = str(player.get("handle", ""))
			_save_account()
			device_flow_status.emit("approved", "SIGNED IN AS " + _handle)
			auth_state_changed.emit(true, _handle)
		elif code == 202:
			_poll_timer.start(_poll_interval_sec)
		elif code == 429:
			_poll_interval_sec = minf(10.0, _poll_interval_sec + 2.0)
			_poll_timer.start(_poll_interval_sec)
		elif code == 403:
			_pending_device_code = ""
			_pending_short_url = ""
			_pending_expires_at_msec = 0
			device_flow_status.emit("denied", "SIGN-IN DENIED IN BROWSER")
		elif code == 410 or code == 404:
			_pending_device_code = ""
			_pending_short_url = ""
			_pending_expires_at_msec = 0
			device_flow_status.emit("expired", "PAIRING CODE EXPIRED")
		else:
			_pending_device_code = ""
			_pending_short_url = ""
			_pending_expires_at_msec = 0
			device_flow_status.emit("error", "SIGN-IN FAILED (HTTP %d)" % code)

func _on_run_http_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var op: String = _run_op
	_run_op = ""
	var data: Dictionary = _parse_json_dict(body)
	if op == "start":
		if result == HTTPRequest.RESULT_SUCCESS and code == 200 and data.has("run_id") and data.has("nonce"):
			_active_run_id = str(data["run_id"])
			_active_run_nonce = str(data["nonce"])
			run_session_ready.emit(_active_run_id)
		elif code == 401:
			_handle_expired_session()
	elif op == "submit":
		if result != HTTPRequest.RESULT_SUCCESS:
			score_submitted.emit(false, {"reason": "network_error"})
			return
		if code == 200 and bool(data.get("accepted", false)):
			_global_best = int(data.get("global_best", _global_best))
			_global_rank = int(data.get("rank", _global_rank))
			_save_account()
			auth_state_changed.emit(true, _handle)
			score_submitted.emit(true, data)
		elif code == 401:
			_handle_expired_session()
			score_submitted.emit(false, {"reason": "session_expired"})
		else:
			score_submitted.emit(false, {"reason": str(data.get("reason", "http_%d" % code))})

func _on_board_http_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		leaderboard_loaded.emit(false, {}, "OFFLINE · COULD NOT REACH SERVER")
		return
	if code != 200:
		leaderboard_loaded.emit(false, {}, "SERVER ERROR (HTTP %d)" % code)
		return
	var raw: Dictionary = _parse_json_dict(body)
	var parsed: Dictionary = parse_leaderboard_response(raw)
	if parsed["me"] is Dictionary and not parsed["me"].is_empty():
		var me_d: Dictionary = parsed["me"]
		_global_best = int(me_d.get("score", _global_best))
		_global_rank = int(me_d.get("rank", _global_rank))
		_save_account()
	leaderboard_loaded.emit(true, parsed, "")

func _on_feedback_http_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		feedback_submitted.emit(false, {"reason": "network_error"})
		return
	var data: Dictionary = _parse_json_dict(body)
	if (code == 200 or code == 201) and bool(data.get("ok", false)):
		feedback_submitted.emit(true, data)
	elif code == 401:
		_handle_expired_session()
		feedback_submitted.emit(false, {"reason": "session_expired"})
	elif code == 429:
		feedback_submitted.emit(false, {"reason": "rate_limited", "retry_after": int(data.get("retry_after", 60))})
	elif code == 503:
		feedback_submitted.emit(false, {"reason": str(data.get("error", "feedback_unconfigured"))})
	else:
		feedback_submitted.emit(false, {"reason": str(data.get("error", "http_%d" % code))})

func _handle_expired_session() -> void:
	_access_token = ""
	_player_id = ""
	_handle = ""
	_global_best = 0
	_global_rank = 0
	_active_run_id = ""
	_active_run_nonce = ""
	_save_account()
	auth_state_changed.emit(false, "")

func _parse_json_dict(body: PackedByteArray) -> Dictionary:
	if body.is_empty():
		return {}
	var text: String = body.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func _load_account() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNT_PATH) == OK:
		_api_base_url = str(cfg.get_value("account", "api_base_url", DEFAULT_API_BASE_URL)).rstrip("/")
		_access_token = str(cfg.get_value("account", "access_token", ""))
		_player_id = str(cfg.get_value("account", "player_id", ""))
		_handle = str(cfg.get_value("account", "handle", ""))
		_global_best = int(cfg.get_value("account", "global_best", 0))
		_global_rank = int(cfg.get_value("account", "global_rank", 0))

func _save_account() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "api_base_url", _api_base_url)
	cfg.set_value("account", "access_token", _access_token)
	cfg.set_value("account", "player_id", _player_id)
	cfg.set_value("account", "handle", _handle)
	cfg.set_value("account", "global_best", _global_best)
	cfg.set_value("account", "global_rank", _global_rank)
	cfg.save(ACCOUNT_PATH)
