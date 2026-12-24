## Non-blocking, bounded analytics batching over [HaivenRestApi].
##
## [method enqueue] never waits for network I/O. Events are deep-copied once,
## receive stable event/session IDs, and keep the same payload across retries.
## The default scheduler runs the pump and diagnostics on later Godot frames.
##
## Nothing is queued or sent until the host sets a consent mode other than
## [constant CONSENT_DISABLED], the default: pass it as the `consent` option or
## call [method set_consent]. The host sets it after applying its own notice,
## consent, age-gating, region and platform rules; the SDK never infers it.
## Under [constant CONSENT_ESSENTIAL] events carry no analytics session id and
## must not be attributed to a player, but the api's transport, not the batcher,
## decides whether a bearer is attached. An event accepted under Essential keeps
## the anonymous api even if consent is raised before the batch is taken. Any
## other event uses `api` while consent is Extended, and the anonymous api if
## consent is lowered before the batch is taken. A batch contains only events
## that share a sender, and that choice holds across its retries. Without an
## `anonymous_api`, Essential queues and sends nothing, like Disabled.
class_name HaivenAnalytics
extends RefCounted

const RestError := preload("haiven_rest_error.gd")
const Rewards := preload("haiven_rewards.gd")

const QUEUE_FULL := "queue_full"
const RETRY_SCHEDULED := "retry_scheduled"
const BATCH_DROPPED := "batch_dropped"
const EVENT_REJECTED := "event_rejected"
const INVALID_CONFIGURATION := "invalid_configuration"

## Nothing is queued or sent. The default.
const CONSENT_DISABLED := "disabled"
## Only `sdk.health` and `game.launch`, which need no consent prompt, with no
## analytics session id. Every other event type is dropped.
const CONSENT_ESSENTIAL := "essential"
## Every event type. Set it only after the player opts in.
const CONSENT_EXTENDED := "extended"
## The only Essential client events.
const ESSENTIAL_EVENT_TYPES: Array[String] = ["sdk.health", "game.launch"]
## Stripped before the request is sent. Set only when the event is accepted under Essential.
const _ACCEPTED_ANONYMOUS := "_acceptedAnonymous"

## A non-fatal pipeline observation. Keys are `kind`, `eventIds`, `attempt`,
## `delaySeconds`, `error`, and `reason`.
signal diagnostic(value: Dictionary)
## Emitted whenever the queue and current batch become idle.
signal idle

var _api: RefCounted
# Sends batches taken under Essential; null when the host supplied none.
var _anonymous_api: RefCounted
var _context: Dictionary
var _options: Dictionary
var _analytics_session_id: String
var _next_event_id: Callable
var _now: Callable
var _delay: Callable
var _start: Callable
var _post: Callable
var _queue: Array[Dictionary] = []
var _pumping := false
var _disposed := false
var _buffered_events := 0
var _dropped_events := 0
var _retry_count := 0
var _configuration_error := ""
var _consent := CONSENT_DISABLED
# Moves on every lowering of the consent mode, so a batch taken before the
# change is dropped rather than sent or retried.
var _consent_epoch := 0


func _init(
	api: RefCounted,
	context: Dictionary,
	options: Dictionary = {},
	analytics_session_id: String = "",
	next_event_id: Callable = Callable(),
	now: Callable = Callable(),
	delay: Callable = Callable(),
	start: Callable = Callable(),
	post: Callable = Callable(),
) -> void:
	_api = api
	_anonymous_api = options.get("anonymous_api") as RefCounted
	_context = context.duplicate(true)
	_options = {
		"batch_size": int(options.get("batch_size", 100)),
		"max_buffered_events": int(options.get("max_buffered_events", 1000)),
		"max_retries": int(options.get("max_retries", 3)),
		"flush_interval_seconds": float(options.get("flush_interval_seconds", 1.0)),
		"initial_retry_delay_seconds": float(options.get("initial_retry_delay_seconds", 1.0)),
		"max_retry_delay_seconds": float(options.get("max_retry_delay_seconds", 30.0)),
	}
	_consent = _recognised_consent(options.get("consent", CONSENT_DISABLED))
	_configuration_error = _validate_options()
	_analytics_session_id = analytics_session_id if analytics_session_id != "" else Rewards.new_uuid_v7()
	_next_event_id = next_event_id if next_event_id.is_valid() else Rewards.new_uuid_v7
	_now = now if now.is_valid() else _utc_now
	_delay = delay if delay.is_valid() else _default_delay
	_start = start if start.is_valid() else _defer
	_post = post if post.is_valid() else _defer


## Adds an event without waiting for a frame, timer, or network request.
## Returns false when the consent mode does not allow the event type, when the
## memory bound has been reached, or after [method dispose].
func enqueue(type: String, properties: Dictionary = {}, occurred_at: String = "") -> bool:
	if _disposed:
		return false
	if _configuration_error != "":
		_publish(_diagnostic(INVALID_CONFIGURATION, [], 0, 0.0, null, _configuration_error))
		return false
	if type == "":
		_publish(_diagnostic(EVENT_REJECTED, [], 0, 0.0, null, "analytics event type is required"))
		return false
	if not _allows(_consent, type):
		return false
	var event := {}
	if _consent == CONSENT_EXTENDED:
		event["analyticsSessionId"] = _analytics_session_id
	elif _consent == CONSENT_ESSENTIAL:
		event[_ACCEPTED_ANONYMOUS] = true
	event["eventId"] = str(_next_event_id.call())
	event["occurredAt"] = occurred_at if occurred_at != "" else str(_now.call())
	event["properties"] = properties.duplicate(true)
	event["type"] = type
	if _buffered_events >= _options["max_buffered_events"]:
		_dropped_events += 1
		_publish(_diagnostic(QUEUE_FULL, [event["eventId"]], 0, 0.0, null, "analytics queue is full"))
		return false
	_queue.append(event)
	_buffered_events += 1
	if not _pumping:
		_pumping = true
		_start.call(_pump)
	return true


func buffered_event_count() -> int:
	return _buffered_events


func dropped_event_count() -> int:
	return _dropped_events


func retry_count() -> int:
	return _retry_count


## The consent mode currently in force: one of the CONSENT_ constants.
func consent() -> String:
	return _consent


## Records a new consent mode from the host. It applies to queued events at
## once: [constant CONSENT_DISABLED] deletes every unsent event, and
## [constant CONSENT_ESSENTIAL] deletes every unsent event it does not allow
## and removes the analytics session id from the rest. A request already in
## flight cannot be recalled, but it is not retried after a lowering. Raising
## the mode never restores a deleted event. Deleted events count as dropped and
## are reported as [constant BATCH_DROPPED]. An unrecognised value is treated
## as [constant CONSENT_DISABLED], and so is Essential without an `anonymous_api`.
func set_consent(mode: String) -> void:
	var next := _recognised_consent(mode)
	var lowered := _consent_rank(next) < _consent_rank(_consent)
	_consent = next
	if not lowered:
		return
	_consent_epoch += 1
	if _queue.is_empty():
		return
	var deleted: Array[String] = []
	var kept: Array[Dictionary] = []
	for event: Dictionary in _queue:
		if not _allows(next, str(event.get("type", ""))):
			deleted.append(str(event.get("eventId", "")))
			continue
		event.erase("analyticsSessionId")
		kept.append(event)
	_queue = kept
	if deleted.is_empty():
		return
	_dropped_events += deleted.size()
	_buffered_events -= deleted.size()
	_publish(_diagnostic(BATCH_DROPPED, deleted, 0, 0.0, null, "telemetry consent withdrawn"))


## Empty when this batcher can accept events; otherwise describes why it cannot.
func configuration_error() -> String:
	return _configuration_error


## Completes after every event accepted before the queue becomes idle is sent
## or dropped. Events enqueued by callbacks before idle are included.
func flush() -> void:
	while _pumping:
		await idle


## Stops future work and drops queued events. An in-flight request may finish,
## but its result is ignored and its batch is counted as dropped.
func dispose() -> void:
	if _disposed:
		return
	_disposed = true
	if not _queue.is_empty():
		var ids := _event_ids(_queue)
		_dropped_events += _queue.size()
		_buffered_events -= _queue.size()
		_queue.clear()
		_publish(_diagnostic(BATCH_DROPPED, ids, 0, 0.0, null, "batcher disposed"))
	if not _pumping:
		idle.emit()


func _pump() -> void:
	if _options["flush_interval_seconds"] > 0.0:
		await _delay.call(_options["flush_interval_seconds"])
	while not _disposed:
		if _queue.is_empty():
			_pumping = false
			idle.emit()
			return
		var batch: Array[Dictionary] = []
		var epoch := _consent_epoch
		# An event accepted under Essential keeps the anonymous api across a later
		# raise. The batch keeps that api for every retry.
		var anonymous := _requires_anonymous(_queue[0])
		var sender: RefCounted = _anonymous_api if anonymous else _api
		while batch.size() < _options["batch_size"] and not _queue.is_empty() and _requires_anonymous(_queue[0]) == anonymous:
			batch.append(_queue.pop_front())
		await _send_with_retry(batch, epoch, sender)
		_buffered_events -= batch.size()
	if _buffered_events > 0:
		# Only an in-flight batch remains: queued events were removed by dispose.
		_dropped_events += _buffered_events
		_buffered_events = 0
	_pumping = false
	idle.emit()


func _send_with_retry(batch: Array[Dictionary], epoch: int, sender: RefCounted) -> void:
	var ids := _event_ids(batch)
	if sender == null:
		# Essential admits nothing without an anonymous api, so this is a guard only.
		_dropped_events += batch.size()
		_publish(_diagnostic(BATCH_DROPPED, ids, 0, 0.0, null, "no anonymous api for an Essential batch"))
		return
	for attempt in range(_options["max_retries"] + 1):
		if _disposed:
			_dropped_events += batch.size()
			_publish(_diagnostic(BATCH_DROPPED, ids, attempt, 0.0, null, "batcher disposed"))
			return
		if epoch != _consent_epoch:
			_dropped_events += batch.size()
			_publish(_diagnostic(BATCH_DROPPED, ids, attempt, 0.0, null, "telemetry consent withdrawn"))
			return
		var response: Variant = await sender.post_sdk_analytics_events({
			"context": _context.duplicate(true),
			"events": _wire_events(batch),
		})
		if _disposed:
			_dropped_events += batch.size()
			_publish(_diagnostic(BATCH_DROPPED, ids, attempt + 1, 0.0, null, "batcher disposed"))
			return
		if response is Dictionary:
			_publish_rejections(response, batch)
			return
		var failure: Variant = response
		if not response is RestError:
			failure = RestError.new(0, response, "analytics reply was not an object")
		if epoch != _consent_epoch:
			_dropped_events += batch.size()
			_publish(_diagnostic(BATCH_DROPPED, ids, attempt + 1, 0.0, failure, "telemetry consent withdrawn"))
			return
		if not failure.is_retryable() or attempt >= _options["max_retries"]:
			_dropped_events += batch.size()
			_publish(_diagnostic(
				BATCH_DROPPED,
				ids,
				attempt + 1,
				0.0,
				failure,
				"retry limit reached" if failure.is_retryable() else "analytics request was refused",
			))
			return
		var retry_attempt := attempt + 1
		var retry_delay := _backoff(retry_attempt)
		_retry_count += 1
		_publish(_diagnostic(RETRY_SCHEDULED, ids, retry_attempt, retry_delay, failure, ""))
		await _delay.call(retry_delay)


func _publish_rejections(response: Dictionary, batch: Array[Dictionary]) -> void:
	var rejected: Variant = response.get("rejected")
	if not rejected is Array:
		return
	for item: Variant in rejected:
		if not item is Dictionary:
			continue
		var index := int(item.get("index", -1))
		var ids: Array[String] = []
		if index >= 0 and index < batch.size():
			ids.append(str(batch[index].get("eventId", "")))
		_publish(_diagnostic(
			EVENT_REJECTED,
			ids,
			0,
			0.0,
			null,
			str(item.get("reason", "server rejected analytics event")),
		))


func _backoff(retry_attempt: int) -> float:
	return minf(
		_options["initial_retry_delay_seconds"] * pow(2.0, retry_attempt - 1),
		_options["max_retry_delay_seconds"],
	)


func _publish(value: Dictionary) -> void:
	_post.call(func() -> void: diagnostic.emit(value))


func _validate_options() -> String:
	if _api == null:
		return "analytics api is required"
	if _options["batch_size"] < 1 or _options["batch_size"] > 100:
		return "analytics batch_size must be 1 to 100"
	if _options["max_buffered_events"] < _options["batch_size"]:
		return "max_buffered_events must be at least batch_size"
	if _options["max_retries"] < 0:
		return "max_retries cannot be negative"
	if _options["flush_interval_seconds"] < 0.0:
		return "flush_interval_seconds cannot be negative"
	if _options["initial_retry_delay_seconds"] <= 0.0:
		return "initial_retry_delay_seconds must be positive"
	if _options["max_retry_delay_seconds"] < _options["initial_retry_delay_seconds"]:
		return "max_retry_delay_seconds must not be smaller than the initial delay"
	return ""


static func _diagnostic(
	kind: String,
	event_ids: Array,
	attempt: int,
	delay_seconds: float,
	error: Variant,
	reason: String,
) -> Dictionary:
	return {
		"kind": kind,
		"eventIds": event_ids.duplicate(),
		"attempt": attempt,
		"delaySeconds": delay_seconds,
		"error": error,
		"reason": reason,
	}


static func _recognised_consent(mode: Variant) -> String:
	if mode is String and (mode == CONSENT_ESSENTIAL or mode == CONSENT_EXTENDED):
		return mode
	return CONSENT_DISABLED


static func _consent_rank(mode: String) -> int:
	if mode == CONSENT_EXTENDED:
		return 2
	if mode == CONSENT_ESSENTIAL:
		return 1
	return 0


# Essential needs an anonymous api: without one, an Essential batch could carry a bearer.
func _allows(mode: String, type: String) -> bool:
	return (mode != CONSENT_ESSENTIAL or _anonymous_api != null) and _permits(mode, type)


func _requires_anonymous(event: Dictionary) -> bool:
	return bool(event.get(_ACCEPTED_ANONYMOUS, false)) or _consent != CONSENT_EXTENDED


func _wire_events(batch: Array[Dictionary]) -> Array:
	var wired: Array = []
	for event: Dictionary in batch:
		var copy := event.duplicate(true)
		copy.erase(_ACCEPTED_ANONYMOUS)
		wired.append(copy)
	return wired


static func _permits(mode: String, type: String) -> bool:
	if mode == CONSENT_EXTENDED:
		return true
	return mode == CONSENT_ESSENTIAL and ESSENTIAL_EVENT_TYPES.has(type)


static func _event_ids(events: Array) -> Array[String]:
	var ids: Array[String] = []
	for event: Dictionary in events:
		ids.append(str(event.get("eventId", "")))
	return ids


static func _utc_now() -> String:
	return Time.get_datetime_string_from_system(true, false) + "Z"


static func _defer(operation: Callable) -> void:
	operation.call_deferred()


static func _default_delay(seconds: float) -> void:
	if seconds > 0.0:
		await (Engine.get_main_loop() as SceneTree).create_timer(seconds).timeout
