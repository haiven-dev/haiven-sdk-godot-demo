# The session, over Godot's own WebSocketPeer.
#
# There is no socket abstraction here and that is the point of difference from
# the other two bindings. `WebSocketPeer` is engine-native and takes no
# injection, so this cannot share the `SocketLike` / `IHaivenSocket` seam that
# TypeScript and C# needed — and it does not need one, because Godot's socket
# already works on every target Godot ships to, which is exactly what that seam
# was buying elsewhere.
#
# What Godot does force instead is POLLING. `WebSocketPeer` has no signals of its
# own: nothing arrives unless someone calls `poll()`, so a session has to be
# driven from a frame callback. That is the shape of this class — signals out,
# a `poll()` in — and it is why an addon cannot simply be constructed and left
# alone the way the TypeScript session can.
class_name HaivenSession
extends RefCounted

# Preloaded by path rather than used as the global `HaivenProtocol` the sibling
# file declares. A `class_name` is registered from the editor's import cache, so
# a global reference makes the addon depend on having been imported — which is
# true for a consumer and false for a headless script run, and the failure is a
# parse error rather than anything that names the cause.
const Protocol := preload("haiven_protocol.gd")
const Guidance := preload("haiven_guidance_lookup.gd")
const ErrorGuidance := preload("haiven_error_guidance.gd")

## Every inbound frame, before the session interprets any of it.
##
## This exists because the classified arms below are NOT exhaustive, and that is
## easy to miss. `auth.success` and `auth.expired` are consumed into
## [signal authenticated] and [signal expired], so a listener connected only to
## [signal reply_received] and [signal event_received] never sees them — which is
## correct for a game and wrong for anything that has to observe the protocol
## rather than use it. A conformance runner asserting on `auth.success` connects
## here; measured in `session_test.gd`, where connecting only the classified arms
## made the handshake reply invisible.
signal frame_received(frame: Dictionary)

## A frame arrived that answers one this client sent.
signal reply_received(frame: Dictionary)

## A frame arrived that this client did not ask for.
signal event_received(frame: Dictionary)

## The handshake completed and the session is usable.
signal authenticated()

## The server lapsed the session. Re-auth has already been sent.
signal expired()

## The server refused the re-auth credential (`auth.failure` on a live socket),
## with its code. Not a lapse: the session stops re-authenticating on this
## socket. [signal credential_action_required] says whether to retry the
## credential on a fresh socket.
signal authentication_failed(code: String)

## The credential owner has to act on the credential behind this socket, a
## [enum HaivenProtocol.CredentialAction] other than [code]RETAIN[/code].
## [br][br]
## [code]RETRY_FRESH_SOCKET[/code] follows a live [code]auth.failure[/code] of
## [code]invalid_token[/code] or [code]unauthorized[/code]: close this session
## and offer the same credential once as the first frame of a new one, whose
## handshake decides. [code]CLEAR[/code] follows a
## [code]1008 credential_revoked[/code], or a [code]1008 unauthorized[/code]
## that closed the first handshake. Ordinary disconnects,
## [code]1013 auth_unavailable[/code], and other [code]auth.failure[/code] codes
## keep the credential and emit nothing.
signal credential_action_required(action: int)

## A frame this SDK refused to decode, with a finite SDK-local code and a
## message. Today the only code is [constant HaivenProtocol.INTEGER_PRECISION_EXCEEDED]:
## the frame carried an integer beyond 2^53 - 1, which `JSON.parse_string`
## would have rounded. The frame is dropped -- no other signal sees it -- and
## the session stays open.
signal decode_error(code: String, message: String)

## The socket closed, with the code and reason the server gave.
signal closed(code: int, reason: String)

## A frame with an `error` arrived, with its code and what to do about it.
## Emitted right after [signal frame_received], for replies, notices and
## `auth.failure` alike. The code is the frame's own, unchanged; an
## unrecognised code gets the `unknown-code` guidance.
signal error_received(code: String, guidance: ErrorGuidance, frame: Dictionary)

enum State { PENDING, AUTHENTICATED, EXPIRED, CLOSED }

var state: State = State.PENDING

## What the close means for the credential, a [enum HaivenProtocol.CloseKind],
## once the session is closed; -1 before. Set before [signal closed] is emitted.
var close_kind: int = -1

## What to do about a close the server gave a reason for, looked up as
## `<code>:<reason>` on the `ws-close` surface; null before the close, and for
## a close without a reason such as a dropped connection. Set before
## [signal closed] is emitted.
var close_guidance: ErrorGuidance = null

## The configured environment, whose docs origin prefixes every guidance docs
## URL. Empty uses the default environment's docs.
var environment := ""

# A WebSocketPeer, or any object with the polling methods this class calls on
# it -- the client conformance runner drives the session through a scripted one.
var _socket: Object
var _token: Callable
var _next_id: Callable
var _counter := 0

# FORCED, exactly as in the other bindings. The socket is writable before it is
# usable: the server reads one frame from a new connection and requires it to be
# `auth`, so anything a caller sends in that window would be consumed as the
# handshake. Every binding pays for this queue.
var _pending: Array[Dictionary] = []

# Requests the server refused or dropped, held for resend after re-auth.
var _awaiting_resend: Array[Dictionary] = []

# Written and not yet answered, oldest first. Only what the server names as
# refused or dropped is resent from here: a request it accepted before a lapse
# has its reply parked and replayed, so a blind resend duplicates it.
var _in_flight: Array[Dictionary] = []

var _opened := false

# Session control frames: never the reply to a request made with [method request].
const _CONTROL_TYPES := {
	Protocol.AUTH_SUCCESS: true,
	Protocol.AUTH_EXPIRED: true,
	Protocol.AUTH_FAILURE: true,
	Protocol.AUTH_EXPIRED_DROPPED: true,
}

# Requests made with [method request], by request id, until a reply, a close or
# their deadline settles them.
var _waiters: Dictionary = {}


## Why a [method request] did not resolve with a reply payload.
enum RequestFailure {
	## The server refused the request: its reply carried `success: false`.
	REFUSED,
	## The session closed before the request was answered. Whether the server
	## acted on it is unknown.
	CLOSED,
	## No reply arrived within the request's `timeout_ms`. A frame not yet
	## written is dropped. One already written is not recalled, and the server
	## may still act on it, but the session never resends it after an expiry or
	## a loss report.
	TIMED_OUT,
}


## A [method request] that did not resolve with a reply payload. The realtime
## counterpart of [HaivenRestError]: GDScript has no catchable exceptions, so
## [method request] returns this value instead of the payload.
## [br][br]
## Branch on [member failure], then on [member code] for a refusal. The code is
## open: one minted after this build is kept, and [method is_recognised] says
## whether this build knows it. [member message] is for a human. A refusal
## because the session had lapsed is never one of these: the session
## re-authenticates and resends that request, and [method request] returns the
## resent request's reply.
class RequestError:
	extends RefCounted

	const WsErrorCode := preload("haiven_ws_error_code.gd")
	const GuidanceLookup := preload("haiven_guidance_lookup.gd")

	## A [enum RequestFailure].
	var failure: int
	## The wire type of the request.
	var type: String
	var request_id: String
	## The server's error code for a refusal; empty otherwise, or when the
	## refusal carried none.
	var code: String
	var message: String
	## What to do about it: the guidance for [member code] on a refusal, the
	## session's close guidance on a close the server gave a reason for, and
	## null otherwise.
	var guidance: ErrorGuidance
	## The refusal as it arrived; empty for a close or a timeout.
	var frame: Dictionary

	func _init(
		why: int,
		request_type: String,
		id: String,
		error_code: String = "",
		what_to_do: ErrorGuidance = null,
		refusal: Dictionary = {},
	) -> void:
		failure = why
		type = request_type
		request_id = id
		code = error_code
		guidance = what_to_do
		frame = refusal
		match why:
			RequestFailure.REFUSED:
				message = "haiven: %s was refused" % type + ("" if code.is_empty() else " (%s)" % code)
			RequestFailure.CLOSED:
				message = "haiven: the session closed before %s was answered" % type
			_:
				message = "haiven: no reply to %s in time" % type

	## Whether this build knows [member code].
	func is_recognised() -> bool:
		return WsErrorCode.is_recognised(code)

	## The default log line: `haiven[<code>]: <message> | next: <next_step> | <docs_url>`.
	func describe() -> String:
		if guidance == null:
			return "haiven[%s]: %s" % [code, message]
		return GuidanceLookup.describe(code, message, guidance)


class _Waiter:
	extends RefCounted

	signal settled(value: Variant)

	var type: String
	var deadline_msec: int


## `token` is a Callable returning the current access token, or an object with a
## `read()` method such as [HaivenTokenStore].
##
## A Callable rather than a String, for the same reason the assembled TypeScript
## client reads through a token store: a token refreshed on the REST side after
## this session was constructed must reach the next handshake, and a captured
## copy cannot.
func _init(socket: Object, token: Variant, next_id: Callable = Callable()) -> void:
	_socket = socket
	_token = token if token is Callable else Callable(token, "read")
	_next_id = next_id if next_id.is_valid() else _default_id


func _default_id() -> String:
	_counter += 1
	return "req-%d" % _counter


## Drives the socket. Call this every frame; nothing arrives without it.
##
## Returns false once the session is closed, so a caller can stop polling
## without having to read [member state].
func poll() -> bool:
	if state == State.CLOSED:
		return false

	_socket.poll()

	var ready: int = _socket.get_ready_state()

	if ready == WebSocketPeer.STATE_OPEN and not _opened:
		_opened = true
		_authenticate()

	while _socket.get_available_packet_count() > 0:
		_receive(_socket.get_packet().get_string_from_utf8())

	_expire_waiters()

	if ready == WebSocketPeer.STATE_CLOSED:
		var was := state
		state = State.CLOSED
		_pending.clear()
		_awaiting_resend.clear()
		_in_flight.clear()
		if was != State.CLOSED:
			var code: int = _socket.get_close_code()
			var reason: String = _socket.get_close_reason()
			close_kind = Protocol.classify_close(code, reason)
			if not reason.is_empty():
				close_guidance = Guidance.lookup(
					Guidance.SURFACE_WS_CLOSE, "%d:%s" % [code, reason], "", environment
				)
			# 1008 unauthorized clears the credential only when it closes the
			# first handshake, so the state the close interrupted decides.
			_require_credential_action(
				Protocol.credential_action_for_socket_close(was == State.PENDING, code, reason)
			)
			_abandon_waiters()
			closed.emit(code, reason)
		return false

	return true


## Sends a frame, queueing it if the session is not usable yet. Returns the frame sent.
func send(type: String, payload: Variant = null) -> Dictionary:
	var frame := Protocol.frame(type, _next_id.call(), payload)

	if state == State.AUTHENTICATED:
		_write(frame)
	elif state == State.CLOSED:
		push_error("haiven: send on a closed session")
	else:
		# PENDING or EXPIRED: the server would either eat this as the handshake
		# or refuse and discard it.
		_pending.append(frame)

	return frame


## Sends a request and returns its reply's payload, the way a generated REST
## method returns its decoded body. Use it with [code]await[/code]:
## [codeblock]
## var notifications = await session.request("notifications.list")
## if notifications is HaivenSession.RequestError:
##     push_warning(notifications.describe())
## [/codeblock]
## The frame goes out exactly as [method send] would send it: queued while the
## session is not usable yet, and resent by the session when the server names it
## as lost to an expiry. The result follows the request, not one write of it, so
## it is the payload of whichever reply answers it first (null for a reply that
## carries none).
## [br][br]
## Returns a [HaivenSession.RequestError] instead when the server refuses the
## request, when the session closes first (or is already closed), or when
## [param timeout_ms] is positive and no reply arrives in time. Deadlines are
## checked by [method poll], so keep polling while a request is outstanding.
## [br][br]
## `chat.typing` and `chat.channel.active` are answered only when refused; send
## them with [method send], since there is no success reply to wait for.
func request(type: String, payload: Variant = null, timeout_ms: int = 0) -> Variant:
	if state == State.CLOSED:
		return RequestError.new(RequestFailure.CLOSED, type, "", "", close_guidance)

	var frame := Protocol.frame(type, _next_id.call(), payload)
	var waiter := _Waiter.new()
	waiter.type = type
	waiter.deadline_msec = Time.get_ticks_msec() + timeout_ms if timeout_ms > 0 else 0
	var request_id: String = frame["requestId"]
	_waiters[request_id] = waiter

	if state == State.AUTHENTICATED:
		_write(frame)
	else:
		_pending.append(frame)

	return await waiter.settled


## Closes the socket deliberately.
func close(code: int = 1000, reason: String = "") -> void:
	if state == State.CLOSED:
		return
	_socket.close(code, reason)


func _authenticate() -> void:
	_write(Protocol.frame(Protocol.AUTH, _next_id.call(), _token.call()))


func _write(frame: Dictionary) -> void:
	if frame.get("type") != Protocol.AUTH:
		_in_flight.append(frame)
	_socket.send_text(JSON.stringify(frame))


# Removes and returns the unanswered request with this id, or an empty Dictionary.
func _take_in_flight(request_id: String) -> Dictionary:
	for index in _in_flight.size():
		if _in_flight[index].get("requestId") == request_id:
			var frame := _in_flight[index]
			_in_flight.remove_at(index)
			return frame
	return {}


# Sends recovered requests now if the session is usable, else after the next auth.success.
func _requeue(frames: Array[Dictionary]) -> void:
	_awaiting_resend.append_array(frames)
	_flush()


func _handle_expired(frame: Dictionary) -> void:
	# A correlated notice names the one request the lapse refused.
	var request_id: String = str(frame.get("requestId", ""))
	if request_id != "":
		var refused := _take_in_flight(request_id)
		if not refused.is_empty():
			_awaiting_resend.append(refused)
	# Re-auth on the SAME socket, once per episode. The server never asked for a
	# reconnect, and a binding that reconnects here pays for a new handshake and
	# loses the receive window for nothing.
	if state == State.EXPIRED:
		return
	state = State.EXPIRED
	expired.emit()
	_authenticate()


# The overflow half of an expiry. It arrives after the auth.success that ended
# the episode, so what it names goes out at once rather than waiting.
func _handle_dropped(frame: Dictionary) -> void:
	var report: Variant = frame.get("payload")
	if typeof(report) != TYPE_DICTIONARY:
		return
	var named: Array[Dictionary] = []
	for id in report.get("requestIds", []):
		var dropped := _take_in_flight(str(id))
		if not dropped.is_empty():
			named.append(dropped)
	# A truncated list is a sample: every request still unanswered is suspect.
	# Read before resending, because a resend is in flight again.
	var suspect: Array[Dictionary] = []
	if report.get("truncated") == true:
		suspect = _in_flight.duplicate()
		_in_flight.clear()
	named.append_array(suspect)
	_requeue(named)


# Settles the request waiting on this reply, if any.
func _settle_waiter(request_id: String, frame: Dictionary) -> void:
	var waiter: _Waiter = _waiters.get(request_id)
	if waiter == null:
		return
	_waiters.erase(request_id)
	if Protocol.succeeded(frame):
		waiter.settled.emit(frame.get("payload"))
		return
	var code := ""
	var frame_error: Variant = frame.get("error")
	if frame_error is String:
		code = frame_error
	waiter.settled.emit(
		RequestError.new(
			RequestFailure.REFUSED,
			waiter.type,
			request_id,
			code,
			Guidance.lookup(Guidance.SURFACE_WS, code, "", environment),
			frame,
		)
	)


# Settles every request whose deadline has passed.
func _expire_waiters() -> void:
	if _waiters.is_empty():
		return
	var now := Time.get_ticks_msec()
	for request_id: String in _waiters.keys():
		var waiter: _Waiter = _waiters[request_id]
		if waiter.deadline_msec > 0 and now >= waiter.deadline_msec:
			_waiters.erase(request_id)
			_abandon(request_id)
			waiter.settled.emit(RequestError.new(RequestFailure.TIMED_OUT, waiter.type, request_id))


# Forgets a request whose wait timed out. A frame still waiting to be written is
# dropped. A written one is not recalled, but it leaves the unanswered set, so no
# expiry notice or loss report can make the session resend it.
func _abandon(request_id: String) -> void:
	for queue: Array[Dictionary] in [_pending, _awaiting_resend]:
		for index in range(queue.size() - 1, -1, -1):
			if queue[index].get("requestId") == request_id:
				queue.remove_at(index)
	_take_in_flight(request_id)


# Settles every request still waiting; the session has closed.
func _abandon_waiters() -> void:
	var waiting := _waiters
	_waiters = {}
	for request_id: String in waiting.keys():
		var waiter: _Waiter = waiting[request_id]
		waiter.settled.emit(
			RequestError.new(RequestFailure.CLOSED, waiter.type, request_id, "", close_guidance)
		)


# Hands a credential action to the owner. Keeping the credential needs no action.
func _require_credential_action(action: int) -> void:
	if action != Protocol.CredentialAction.RETAIN:
		credential_action_required.emit(action)


# Writes the held frames while the session is usable: requests to resend first,
# then those queued before the handshake. Each is taken from its queue only as it
# is written, so one a handler settled or the session gave up on meanwhile stays
# unsent, and the rest wait for the next auth.success if the session lapses.
func _flush() -> void:
	while state == State.AUTHENTICATED:
		var frame: Dictionary
		if not _awaiting_resend.is_empty():
			frame = _awaiting_resend.pop_front()
		elif not _pending.is_empty():
			frame = _pending.pop_front()
		else:
			return
		if _settle_if_timed_out(str(frame.get("requestId", ""))):
			continue
		_write(frame)


# Settles a request whose deadline has passed as timed out, before its held
# frame is written. Deadlines are otherwise checked after a poll's frames are
# read, so an auth.success in that same poll would write a request its caller
# is about to be told timed out, and a retry would send it twice.
func _settle_if_timed_out(request_id: String) -> bool:
	var waiter: _Waiter = _waiters.get(request_id)
	if waiter == null or waiter.deadline_msec <= 0 or Time.get_ticks_msec() < waiter.deadline_msec:
		return false
	_waiters.erase(request_id)
	_abandon(request_id)
	waiter.settled.emit(RequestError.new(RequestFailure.TIMED_OUT, waiter.type, request_id))
	return true


func _receive(text: String) -> void:
	var frame := Protocol.parse(text)
	if frame.is_empty():
		return

	# The parse above has already rounded any integer beyond 2^53 - 1, so the
	# check reads the raw text. Before frame_received: a rounded frame is
	# announced nowhere, not even raw.
	var unsafe := Protocol.find_unsafe_integer(text)
	if unsafe != "":
		decode_error.emit(
			Protocol.INTEGER_PRECISION_EXCEEDED,
			"integer %s exceeds 2^53 - 1 and cannot be decoded without rounding" % unsafe,
		)
		return

	# An application reply settles its awaited request before any signal sees
	# the frame, so a handler that closes the session on this reply cannot turn
	# an answered request into a closed one.
	var settled_type: String = frame.get("type", "")
	if Protocol.is_reply(frame) and not _CONTROL_TYPES.has(settled_type):
		var settled_id: String = str(frame.get("requestId", ""))
		if settled_id != "":
			_settle_waiter(settled_id, frame)

	# Raw first among the signals, and unconditionally. Emitting after the
	# interpretation below would put the early returns between a frame and its
	# own announcement.
	frame_received.emit(frame)
	var frame_error: Variant = frame.get("error")
	if frame_error is String and not (frame_error as String).is_empty():
		error_received.emit(
			frame_error, Guidance.lookup(Guidance.SURFACE_WS, frame_error, "", environment), frame
		)

	var type: String = frame.get("type", "")

	if type == Protocol.AUTH_SUCCESS:
		# A replayed handshake reply on an authenticated session changes nothing.
		if state == State.AUTHENTICATED:
			return
		state = State.AUTHENTICATED
		authenticated.emit()
		_flush()
		return

	if type == Protocol.AUTH_EXPIRED:
		_handle_expired(frame)
		return

	if type == Protocol.AUTH_FAILURE:
		# Stay expired and stop: a further auth.expired starts no re-auth.
		# Same-socket refusal is not proof the credential is invalid: a fresh
		# first-frame handshake is the authoritative check.
		state = State.EXPIRED
		var failure_code := str(frame.get("error", ""))
		_require_credential_action(Protocol.credential_action_for_authentication_failure(failure_code))
		authentication_failed.emit(failure_code)
		return

	if type == Protocol.AUTH_EXPIRED_DROPPED:
		_handle_dropped(frame)
		return

	# The one classification, through the one function that asks has().
	if Protocol.is_reply(frame):
		var answered: String = str(frame.get("requestId", ""))
		if answered != "":
			_take_in_flight(answered)
		reply_received.emit(frame)
	else:
		event_received.emit(frame)
