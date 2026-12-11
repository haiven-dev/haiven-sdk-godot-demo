## Receives the sign-in redirect on a loopback port, for desktop games.
##
## Desktop hosts have no custom-scheme or app-link registration, so the browser
## returns to an HTTP redirect on this machine (RFC 8252 section 7.3). The
## redirect is an exact identifier on the Haiven side, so the port comes from
## the registered redirect rather than being chosen at random, and the host is
## the literal 127.0.0.1 (or [::1]), never `localhost`.
## [codeblock]
## var receiver := HaivenLoopbackReceiver.new()  # http://127.0.0.1:47620/haiven/callback
## add_child(receiver)
## receiver.callback_received.connect(func(url: String) -> void: handoff.complete(url))
## if receiver.start().ok:
##     handoff.begin_login()
## [/codeblock]
## The receiver answers one matching `GET` with a static page that echoes
## nothing from the request, emits [signal callback_received] with the full
## callback URL, and stops. A request for any other path (a browser's favicon
## probe, say) gets a 404 and does not end the wait. The callback URL is handed
## over unparsed, so [method HaivenHandoff.complete] performs the redirect and
## state checks. It never logs the request. Not available on Web exports, which
## have no sockets.
class_name HaivenLoopbackReceiver
extends Node

const Config := preload("haiven_config.gd")
const Guidance := preload("haiven_guidance_lookup.gd")
const SdkErrorCode := preload("haiven_sdk_error_code.gd")

## The browser arrived at the redirect path; [param callback_url] is the full
## URL it requested, query included. The receiver has stopped.
signal callback_received(callback_url: String)

## The Godot default redirect this receiver serves when given none.
const DEFAULT_REDIRECT_URI := Config.DEFAULT_REDIRECT_URI
## The most a request's line and headers may take before it is refused.
const MAX_REQUEST_BYTES := 8192
## How long a connection may take to send its request before it is dropped.
const REQUEST_TIMEOUT_MSEC := 10000

const _COMPLETED_PAGE := (
	'<!doctype html><html><head><meta charset="utf-8"><title>Haiven</title></head>'
	+ '<body style="font-family:sans-serif;margin:3em"><h1>Haiven</h1>'
	+ "<p>Sign-in finished. You can close this tab and return to the game.</p></body></html>"
)

var _redirect_uri: String
var _environment: String
var _scheme_authority := ""
var _address := ""
var _port := 0
var _path := ""
var _server: TCPServer = null
# Accepted connections still sending their request: {peer, buffer, started}.
var _connections: Array[Dictionary] = []


## [param redirect_uri] is the registered loopback redirect, an `http` URL on
## 127.0.0.1 or [::1] with an explicit port. [param environment] picks the docs
## origin of a failure's guidance.
func _init(redirect_uri: String = DEFAULT_REDIRECT_URI, environment: String = "") -> void:
	_redirect_uri = redirect_uri
	_environment = environment


## The redirect this receiver serves.
func redirect_uri() -> String:
	return _redirect_uri


## Binds the redirect's address and port. Call it before opening the browser,
## so a port already in use fails the sign-in instead of stranding it. Returns
## `{ok: true}`, or `{ok: false, error, error_code, guidance}` where
## `error_code` is `redirect_port_in_use` for a port that could not be bound,
## `redirect_uri_localhost` for a `localhost` redirect, and empty for another
## redirect this receiver cannot serve.
func start() -> Dictionary:
	if is_listening():
		return {"ok": true}
	var invalid := _parse_redirect()
	if invalid != "":
		var code := SdkErrorCode.REDIRECT_URI_LOCALHOST if invalid == "localhost_redirect" else ""
		return _failure(invalid, code)
	var server := TCPServer.new()
	if server.listen(_port, _address) != OK:
		return _failure("listen_failed", SdkErrorCode.REDIRECT_PORT_IN_USE)
	_server = server
	set_process(true)
	return {"ok": true}


## Stops listening and drops any connection still sending its request.
func stop() -> void:
	for connection in _connections:
		(connection["peer"] as StreamPeerTCP).disconnect_from_host()
	_connections.clear()
	if _server != null:
		_server.stop()
		_server = null
	set_process(false)


## Whether the receiver is waiting for the browser.
func is_listening() -> bool:
	return _server != null and _server.is_listening()


## Accepts and serves pending connections. [method _process] calls it every
## frame while listening; call it yourself when the node is not processing.
func poll() -> void:
	if not is_listening():
		return
	while _server != null and _server.is_connection_available():
		_connections.append({
			"peer": _server.take_connection(),
			"buffer": PackedByteArray(),
			"started": Time.get_ticks_msec(),
		})
	for connection in _connections.duplicate():
		var callback := _serve(connection)
		if callback != "":
			stop()
			callback_received.emit(callback)
			return


func _process(_delta: float) -> void:
	poll()


func _exit_tree() -> void:
	stop()


# Reads what has arrived on one connection and answers it once its request line
# and headers are complete. Returns the callback URL for a matching request.
func _serve(connection: Dictionary) -> String:
	var peer: StreamPeerTCP = connection["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_drop(connection)
		return ""
	var buffer: PackedByteArray = connection["buffer"]
	var available := peer.get_available_bytes()
	if available > 0:
		var read: Array = peer.get_partial_data(mini(available, MAX_REQUEST_BYTES - buffer.size()))
		if int(read[0]) == OK:
			buffer.append_array(read[1])
			connection["buffer"] = buffer
	var text := buffer.get_string_from_ascii()
	if text.find("\r\n\r\n") < 0:
		if buffer.size() >= MAX_REQUEST_BYTES:
			_respond(connection, "400 Bad Request", "text/plain; charset=utf-8", "Bad request")
		elif Time.get_ticks_msec() - int(connection["started"]) > REQUEST_TIMEOUT_MSEC:
			_drop(connection)
		return ""

	var parts := text.get_slice("\r\n", 0).split(" ")
	if parts.size() != 3 or parts[0] != "GET" or not parts[2].begins_with("HTTP/1.") or not parts[1].begins_with("/"):
		_respond(connection, "400 Bad Request", "text/plain; charset=utf-8", "Bad request")
		return ""
	var target: String = parts[1]
	if target.get_slice("?", 0) != _path:
		_respond(connection, "404 Not Found", "text/plain; charset=utf-8", "Not found")
		return ""
	_respond(connection, "200 OK", "text/html; charset=utf-8", _COMPLETED_PAGE)
	return _scheme_authority + target


func _respond(connection: Dictionary, status: String, content_type: String, body: String) -> void:
	var payload := body.to_utf8_buffer()
	var head := (
		"HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
		% [status, content_type, payload.size()]
	)
	var peer: StreamPeerTCP = connection["peer"]
	peer.put_data(head.to_ascii_buffer() + payload)
	_drop(connection)


func _drop(connection: Dictionary) -> void:
	(connection["peer"] as StreamPeerTCP).disconnect_from_host()
	_connections.erase(connection)


# Splits the redirect into what the server binds. Returns why it cannot be
# served, or an empty String.
func _parse_redirect() -> String:
	if not _redirect_uri.begins_with("http://") or _redirect_uri.contains("#"):
		return "unsupported_redirect_uri"
	var rest := _redirect_uri.trim_prefix("http://")
	var slash := rest.find("/")
	var authority := rest if slash < 0 else rest.left(slash)
	var path := "/" if slash < 0 else rest.substr(slash).get_slice("?", 0)
	var host := authority
	var port_text := ""
	if authority.begins_with("["):
		var bracket := authority.find("]")
		host = authority.substr(1, bracket - 1) if bracket > 0 else ""
		port_text = authority.substr(bracket + 2) if bracket > 0 and authority.substr(bracket + 1, 1) == ":" else ""
	elif authority.contains(":"):
		host = authority.get_slice(":", 0)
		port_text = authority.get_slice(":", 1)
	if host.to_lower() == "localhost":
		return "localhost_redirect"
	if host != "127.0.0.1" and host != "::1":
		return "unsupported_redirect_uri"
	if not port_text.is_valid_int() or int(port_text) <= 0 or int(port_text) > 65535:
		return "unsupported_redirect_uri"
	_address = host
	_port = int(port_text)
	_path = path
	_scheme_authority = "http://" + authority
	return ""


func _failure(error: String, error_code: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"error_code": error_code,
		"guidance": Guidance.lookup(Guidance.SURFACE_SDK, error_code, "", _environment),
	}
