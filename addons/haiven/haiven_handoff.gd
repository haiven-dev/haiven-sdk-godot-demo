## Engine-native game-login handoff with S256 PKCE.
##
## The coordinator owns only transient verifier state. A game delivers its
## custom-scheme callback to [method complete], which consumes that state before
## making the exchange. Successful credentials are written to the shared token
## store that [HaivenSession] reads for every handshake.
class_name HaivenHandoff
extends Node

signal completed(credential: Dictionary)
signal failed(error: String)

const Protocol := preload("haiven_protocol.gd")
const HttpTransport := preload("haiven_http_transport.gd")
const Config := preload("haiven_config.gd")
const Guidance := preload("haiven_guidance_lookup.gd")
const SdkErrorCode := preload("haiven_sdk_error_code.gd")
const RestError := preload("haiven_rest_error.gd")
const DEFAULT_TRANSACTION_LIFETIME_MSEC := 15 * 60 * 1000
const PKCE_BYTES := 32
const FORM_CONTENT_TYPE := "Content-Type: application/x-www-form-urlencoded"
const END_EXPIRED := "expired"
const END_REST_401 := "rest_401"
const END_WS_EXPIRED := "ws_expired"
## A `1008 credential_revoked` close: the player or an operator revoked it.
const END_CREDENTIAL_REVOKED := "credential_revoked"
## A handshake refused with `1008 unauthorized`, including the fresh-socket
## retry after a refused same-socket re-auth.
const END_CREDENTIAL_REFUSED := "credential_refused"

var _entry_url: String
var _exchange_url: String
var _integration_id: String
var _redirect_url: String
var _instructions_id: String
var _screen_hint: String
var _transaction_lifetime_msec: int
var _tokens: RefCounted
var _launch_url: Callable
var _exchange: Callable
var _now: Callable
var _random_bytes: Callable
var _transactions: Dictionary = {}
var _configuration_error := ""
var _id_mismatch := false
var _environment := ""

# The SDK error code for each failure this coordinator reports. A failure not
# listed here is an internal fault no configuration or player action explains,
# and gets the `unknown-code` guidance. A callback for another redirect did reach
# the game, but not for the sign-in it started: like the JS reference binding, it
# gets the same answer as an unknown state, so the caller starts a new one.
const _ERROR_CODES := {
	"invalid_entry_url": SdkErrorCode.CONFIG_INVALID_BASE_URL,
	"invalid_exchange_url": SdkErrorCode.CONFIG_INVALID_BASE_URL,
	"missing_integration_id": SdkErrorCode.CONFIG_MISSING_INTEGRATION_ID,
	"environment_id and integration_id must match.": SdkErrorCode.CONFIG_MISSING_INTEGRATION_ID,
	"callback_target_mismatch": SdkErrorCode.STATE_MISMATCH,
	"missing_state": SdkErrorCode.STATE_MISMATCH,
	"unknown_or_consumed_state": SdkErrorCode.STATE_MISMATCH,
	"expired_transaction": SdkErrorCode.LOGIN_TIMEOUT,
	"callback_error:access_denied": SdkErrorCode.LOGIN_CANCELLED,
	"exchange_timeout": SdkErrorCode.TRANSPORT_UNREACHABLE,
	"exchange_http_0": SdkErrorCode.TRANSPORT_UNREACHABLE,
	"invalid_credential": SdkErrorCode.INVALID_CREDENTIAL,
	"forbidden_refresh_credential": SdkErrorCode.INVALID_CREDENTIAL,
	"integer_precision_exceeded": SdkErrorCode.INVALID_CREDENTIAL,
}


## Required options are `entry_url`, `exchange_url`, `redirect_url`, and
## `environment_id` (`integration_id` is that same value). `launch_url`, `exchange`, `now`, and `random_bytes` are host
## seams for platforms or deterministic tests; omitted launch/exchange call
## [method OS.shell_open] and an engine [HTTPRequest], respectively. That
## request has [HaivenHttpTransport]'s bounds: a finite timeout, a body cap, and
## no redirects.
## [br][br]
## Without `entry_url` and `exchange_url`, the options are a game
## configuration instead, read by [HaivenConfig]: `environment`,
## `environment_id` or `integration_id`, `redirect_uri` (or `redirect_url`) and `api_base_url`.
## The environment preset derives both URLs, and the redirect defaults to
## [constant HaivenConfig.DEFAULT_REDIRECT_URI]. A configuration [HaivenConfig]
## refuses fails every call with its SDK code. `environment` also picks the
## docs origin of each failure's guidance.
## [br][br]
## Every failure result is `{ok: false, error, error_code, guidance}`. `error`
## is unchanged; `error_code` is a [HaivenSdkErrorCode] value, or the server's
## REST code when it refused the exchange with one, and is empty for an
## internal fault; `guidance` is a [HaivenErrorGuidance].
func _init(
	options: Dictionary,
	tokens: RefCounted,
	launch_url: Callable = Callable(),
	exchange: Callable = Callable(),
	now: Callable = Callable(),
	random_bytes: Callable = Callable(),
) -> void:
	_environment = String(options.get("environment", ""))
	var config: Config = null
	if not options.has("entry_url") and not options.has("exchange_url"):
		var configured := options.duplicate()
		if not configured.has("redirect_uri"):
			configured["redirect_uri"] = options.get("redirect_url", "")
		config = Config.new(configured)
		_environment = config.environment
		_entry_url = config.sign_in_url
		_exchange_url = config.exchange_url
		_integration_id = config.integration_id
		_redirect_url = config.redirect_uri
	else:
		_entry_url = String(options.get("entry_url", ""))
		_exchange_url = String(options.get("exchange_url", ""))
		var has_environment_id := options.has("environment_id")
		var has_integration_id := options.has("integration_id")
		var environment_value := String(options.get("environment_id", ""))
		var integration_value := String(options.get("integration_id", ""))
		if has_environment_id and has_integration_id and environment_value != integration_value:
			_id_mismatch = true
			_integration_id = ""
		elif has_environment_id:
			_integration_id = environment_value
		else:
			_integration_id = integration_value
		_redirect_url = String(options.get("redirect_url", ""))
	_instructions_id = String(options.get("instructions_id", ""))
	_screen_hint = String(options.get("screen_hint", ""))
	_transaction_lifetime_msec = int(options.get(
		"transaction_lifetime_msec", DEFAULT_TRANSACTION_LIFETIME_MSEC
	))
	_tokens = tokens
	_launch_url = launch_url if launch_url.is_valid() else _open_url
	_exchange = exchange if exchange.is_valid() else _http_exchange
	_now = now if now.is_valid() else _system_now
	_random_bytes = random_bytes if random_bytes.is_valid() else _secure_random_bytes
	_configuration_error = (
		config.error_code if config != null and not config.is_valid() else _validate_configuration()
	)


## Starts a one-use transaction, launches the first-party login page, and
## returns `{ok, authorization_url, state}`. Launch failures discard the
## verifier rather than leaving a transaction that can unexpectedly complete.
func begin_login() -> Dictionary:
	if not _configuration_error.is_empty():
		return _failure(_configuration_error)

	var verifier := _base64_url(_as_bytes(_random_bytes.call(PKCE_BYTES)))
	var state := _base64_url(_as_bytes(_random_bytes.call(PKCE_BYTES)))
	if verifier.length() < 43 or state.length() < 43:
		return _failure("insufficient_entropy")

	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return _failure("sha256_unavailable")
	if context.update(verifier.to_utf8_buffer()) != OK:
		return _failure("sha256_unavailable")
	var challenge := _base64_url(context.finish())

	_transactions[state] = {
		"code_verifier": verifier,
		"created_at_msec": int(_now.call()),
	}
	var authorization_url := _build_authorization_url(state, challenge)
	var launch_result: Variant = _launch_url.call(authorization_url)
	if launch_result is int and int(launch_result) != OK:
		_transactions.erase(state)
		return _failure("url_launch_failed")

	return {
		"ok": true,
		"authorization_url": authorization_url,
		"state": state,
	}


## Reuses the credential the token store saved, so a restart does not send the
## player back to the browser. Call it before [method begin_login]: it returns
## `{ok: true, credential}` or `{ok: false, error: "no_saved_credential"}`, and
## the caller then begins a handoff. Finding nothing is not a failure, so it does
## not emit [signal failed]. A saved credential past its expiry is cleared. A
## reused credential emits [signal completed] like a finished handoff.
func resume() -> Dictionary:
	if not _configuration_error.is_empty():
		return _failure(_configuration_error)
	var none := {"ok": false, "error": "no_saved_credential"}
	if not _tokens.has_method("load_credential"):
		return none
	var loaded: Variant = _tokens.call("load_credential")
	if not loaded is Dictionary or (loaded as Dictionary).is_empty():
		return none
	var saved: Dictionary = loaded
	var access_token: Variant = saved.get("access_token")
	var saved_expiry: Variant = saved.get("expires_at_msec", -1)
	# A store that round-trips through JSON hands back a whole float, which
	# compares exactly; a relative-tolerance check would also pass fractions.
	var expiry_is_integer := (
		saved_expiry is int
		or (saved_expiry is float and float(saved_expiry) == floorf(float(saved_expiry)))
	)
	var expires_at := int(saved_expiry) if expiry_is_integer else 0
	if (
		not access_token is String
		or String(access_token).is_empty()
		or not expiry_is_integer
		or (expires_at >= 0 and int(_now.call()) >= expires_at)
	):
		_tokens.call("clear")
		return none
	_tokens.call("write", access_token, expires_at)
	var credential := {
		"access_token": access_token,
		"token_type": "Bearer",
		"expires_at_msec": expires_at,
	}
	completed.emit(credential)
	return {"ok": true, "credential": credential}


## Clears a bearer ended by metadata expiry, REST 401, auth.expired, a
## `1008 credential_revoked` close, or a handshake refused with
## `1008 unauthorized`, and starts a fresh handoff. Game credentials never use
## the web refresh route.
func restart_login(reason: String) -> Dictionary:
	if reason not in [END_EXPIRED, END_REST_401, END_WS_EXPIRED, END_CREDENTIAL_REVOKED, END_CREDENTIAL_REFUSED]:
		return _failure("invalid_credential_end_reason")
	_tokens.call("clear")
	return begin_login()


## Delivers the callback URI and exchanges its code. The returned dictionary is
## `{ok: true, credential: {access_token, token_type, expires_at_msec}}` or
## `{ok: false, error}`, where `expires_at_msec` is -1 for a durable credential
## (one with no fixed expiry). State is consumed before the network request.
func complete(callback_url: String) -> Dictionary:
	if not _configuration_error.is_empty():
		return _failure(_configuration_error)

	var callback := _parse_absolute_url(callback_url)
	var expected := _parse_absolute_url(_redirect_url)
	if callback.is_empty() or not _same_callback_target(callback, expected):
		return _failure("callback_target_mismatch")

	var callback_query: Dictionary = callback["query"]
	var state := String(callback_query.get("state", ""))
	if state.is_empty():
		return _failure("missing_state")
	if callback_query.has("error"):
		_transactions.erase(state)
		return _failure("callback_error:%s" % String(callback_query["error"]))
	var code := String(callback_query.get("code", ""))
	if code.is_empty():
		_transactions.erase(state)
		return _failure("missing_code")

	# `take` is the one-use boundary. Mismatch, replay, and cancellation all land
	# here without allowing attacker-controlled input to reach the exchange.
	var transaction: Dictionary = _transactions.get(state, {})
	_transactions.erase(state)
	if transaction.is_empty():
		return _failure("unknown_or_consumed_state")
	if int(_now.call()) - int(transaction["created_at_msec"]) > _transaction_lifetime_msec:
		return _failure("expired_transaction")

	var body := _form_encode([
		["code", code],
		["code_verifier", String(transaction["code_verifier"])],
		["integration_id", _integration_id],
		["redirect_uri", _redirect_url],
	])
	var response: Dictionary = await _exchange.call(
		_exchange_url,
		PackedStringArray([FORM_CONTENT_TYPE]),
		body,
	)
	var parsed := _parse_exchange_response(response)
	if not parsed.get("ok", false):
		return _failure(String(parsed.get("error", "exchange_failed")), parsed.get("refusal"))

	var credential: Dictionary = parsed["credential"]
	_tokens.call("write", credential["access_token"], credential["expires_at_msec"])
	completed.emit(credential)
	return {"ok": true, "credential": credential}


## Cancels a pending callback transaction. Returns false if it was already
## consumed, expired, cancelled, or never belonged to this coordinator.
func cancel(state: String) -> bool:
	if not _transactions.has(state):
		return false
	_transactions.erase(state)
	return true


func _http_exchange(url: String, headers: PackedStringArray, body: String) -> Dictionary:
	var request := _new_exchange_request()
	add_child(request)
	var request_error := request.request(url, headers, HTTPClient.METHOD_POST, body)
	if request_error != OK:
		request.queue_free()
		return {"status": 0, "body": "", "transport_error": request_error}
	var raw: Array = await request.request_completed
	request.queue_free()
	return {
		"result": int(raw[0]),
		"status": int(raw[1]),
		"headers": raw[2],
		"body": (raw[3] as PackedByteArray).get_string_from_utf8(),
	}


## The default exchange's request, bounded like [HaivenHttpTransport]. Without
## a timeout a stalled exchange would never settle [method complete]; a
## redirect would carry the code and verifier to another URL.
func _new_exchange_request() -> HTTPRequest:
	var request := HTTPRequest.new()
	request.timeout = HttpTransport.DEFAULT_TIMEOUT_SECONDS
	request.body_size_limit = HttpTransport.DEFAULT_BODY_SIZE_LIMIT
	request.max_redirects = 0
	return request


func _parse_exchange_response(response: Dictionary) -> Dictionary:
	var result := int(response.get("result", HTTPRequest.RESULT_SUCCESS))
	if result == HTTPRequest.RESULT_TIMEOUT:
		return {"ok": false, "error": "exchange_timeout"}
	if result != HTTPRequest.RESULT_SUCCESS:
		# No complete response arrived (a refused connection, a redirect, a body
		# over the cap). A partial 2xx body is never read as a credential.
		var status := int(response.get("status", 0))
		return {"ok": false, "error": "exchange_http_%d" % (0 if status >= 200 and status < 300 else status)}
	if int(response.get("status", 0)) < 200 or int(response.get("status", 0)) >= 300:
		var status := int(response.get("status", 0))
		return {
			"ok": false,
			"error": "exchange_http_%d" % status,
			# Read for guidance only: its code and reason, never its message.
			"refusal": RestError.new(status, String(response.get("body", "")), "", null, _environment)
			if status > 0 else null,
		}
	var text := String(response.get("body", ""))
	var value: Variant = JSON.parse_string(text)
	if not value is Dictionary:
		return {"ok": false, "error": "invalid_credential"}
	# The parse has already rounded an integer beyond 2^53 - 1 (`expires_in`,
	# say), so the check reads the raw text and refuses rather than trusting it.
	if Protocol.find_unsafe_integer(text) != "":
		return {"ok": false, "error": Protocol.INTEGER_PRECISION_EXCEEDED}
	var payload: Dictionary = value
	if payload.has("refresh_token"):
		return {"ok": false, "error": "forbidden_refresh_credential"}
	var access_token: Variant = payload.get("access_token")
	var token_type: Variant = payload.get("token_type")
	var expires_in: Variant = payload.get("expires_in")
	# Present but null for a durable credential, which has no fixed expiry.
	var durable := payload.has("expires_in") and expires_in == null
	# A finite lifetime is a whole number of seconds. The
	# comparison is exact: is_equal_approx scales its tolerance with the value
	# and would accept 86400.5.
	var expiry_is_integer := (
		expires_in is int
		or (expires_in is float and float(expires_in) == floorf(float(expires_in)))
	)
	if (
		not access_token is String
		or String(access_token).is_empty()
		or not token_type is String
		or String(token_type).is_empty()
		or not (durable or (expiry_is_integer and int(expires_in) >= 0))
	):
		return {"ok": false, "error": "invalid_credential"}
	return {
		"ok": true,
		"credential": {
			"access_token": access_token,
			"token_type": token_type,
			"expires_at_msec": -1 if durable else int(_now.call()) + int(expires_in) * 1000,
		},
	}


func _build_authorization_url(state: String, challenge: String) -> String:
	var fragmentless := _entry_url.get_slice("#", 0)
	var base := fragmentless.get_slice("?", 0)
	var original_query := ""
	var question := fragmentless.find("?")
	if question >= 0:
		original_query = fragmentless.substr(question + 1)
	var replacements := {
		"integration_id": _integration_id,
		"completion": "redirect",
		"redirect_uri": _redirect_url,
		"state": state,
		"code_challenge": challenge,
		"code_challenge_method": "S256",
	}
	if not _instructions_id.is_empty():
		replacements["instructions_id"] = _instructions_id
	if not _screen_hint.is_empty():
		replacements["screen_hint"] = _screen_hint

	var fields: Array = []
	for field in original_query.split("&", false):
		var raw_name := String(field).get_slice("=", 0)
		if not replacements.has(_query_decode(raw_name)):
			fields.append(field)
	for name in replacements:
		fields.append("%s=%s" % [_query_encode(name), _query_encode(replacements[name])])
	return base + "?" + "&".join(fields)


func _same_callback_target(callback: Dictionary, expected: Dictionary) -> bool:
	if (
		callback["scheme"] != expected["scheme"]
		or callback["host"] != expected["host"]
		or callback["port"] != expected["port"]
		or callback["path"] != expected["path"]
	):
		return false
	var callback_query: Dictionary = callback["query"]
	for name in expected["query"]:
		if callback_query.get(name) != expected["query"][name]:
			return false
	return true


func _parse_absolute_url(value: String) -> Dictionary:
	var scheme_end := value.find("://")
	if scheme_end <= 0:
		return {}
	var scheme := value.substr(0, scheme_end).to_lower()
	var remainder := value.substr(scheme_end + 3).get_slice("#", 0)
	var query_text := ""
	var question := remainder.find("?")
	if question >= 0:
		query_text = remainder.substr(question + 1)
		remainder = remainder.substr(0, question)
	var slash := remainder.find("/")
	var authority := remainder if slash < 0 else remainder.substr(0, slash)
	var path := "" if slash < 0 else remainder.substr(slash)
	if authority.is_empty() or authority.contains("@"):
		return {}
	var host := authority
	var port := ""
	if authority.begins_with("["):
		var bracket := authority.find("]")
		if bracket < 0:
			return {}
		host = authority.substr(0, bracket + 1)
		if authority.length() > bracket + 1:
			if authority[bracket + 1] != ":":
				return {}
			port = authority.substr(bracket + 2)
	else:
		var colon := authority.rfind(":")
		if colon >= 0:
			host = authority.substr(0, colon)
			port = authority.substr(colon + 1)
	return {
		"scheme": scheme,
		"host": host.to_lower(),
		"port": port,
		"path": path,
		"query": _parse_query(query_text),
		"fragment": value.get_slice("#", 1) if value.contains("#") else "",
	}


func _parse_query(value: String) -> Dictionary:
	var result := {}
	for field in value.split("&", false):
		var text := String(field)
		var equals := text.find("=")
		var name := text if equals < 0 else text.substr(0, equals)
		var field_value := "" if equals < 0 else text.substr(equals + 1)
		result[_query_decode(name)] = _query_decode(field_value)
	return result


func _form_encode(fields: Array) -> String:
	var encoded: PackedStringArray = []
	for field in fields:
		encoded.append("%s=%s" % [_query_encode(field[0]), _query_encode(field[1])])
	return "&".join(encoded)


func _query_encode(value: Variant) -> String:
	return String(value).uri_encode()


func _query_decode(value: String) -> String:
	return value.replace("+", " ").uri_decode()


func _validate_configuration() -> String:
	if _id_mismatch:
		return "environment_id and integration_id must match."
	var entry := _parse_absolute_url(_entry_url)
	var exchange := _parse_absolute_url(_exchange_url)
	var redirect := _parse_absolute_url(_redirect_url)
	if entry.is_empty() or not _is_secure_web_target(entry):
		return "invalid_entry_url"
	if exchange.is_empty() or not _is_secure_web_target(exchange):
		return "invalid_exchange_url"
	if redirect.is_empty() or not String(redirect["fragment"]).is_empty():
		return "invalid_redirect_url"
	if _integration_id.strip_edges().is_empty():
		return "missing_integration_id"
	if _transaction_lifetime_msec <= 0:
		return "invalid_transaction_lifetime"
	if _tokens == null or not _tokens.has_method("write") or not _tokens.has_method("clear"):
		return "invalid_token_store"
	return ""


func _is_secure_web_target(url: Dictionary) -> bool:
	if url["scheme"] == "https":
		return true
	return url["scheme"] == "http" and url["host"] in ["127.0.0.1", "localhost", "[::1]"]


func _failure(error: String, refusal: Variant = null) -> Dictionary:
	failed.emit(error)
	var error_code: String = _ERROR_CODES.get(error, error if SdkErrorCode.is_recognised(error) else "")
	var guidance: RefCounted = Guidance.lookup(Guidance.SURFACE_SDK, error_code, "", _environment)
	if refusal is RestError:
		error_code = (refusal as RestError).code
		guidance = (refusal as RestError).guidance
	return {"ok": false, "error": error, "error_code": error_code, "guidance": guidance}


func _base64_url(value: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(value).replace("+", "-").replace("/", "_").rstrip("=")


func _as_bytes(value: Variant) -> PackedByteArray:
	return value if value is PackedByteArray else PackedByteArray()


func _secure_random_bytes(size: int) -> PackedByteArray:
	return Crypto.new().generate_random_bytes(size)


func _system_now() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


func _open_url(url: String) -> int:
	return OS.shell_open(url)
