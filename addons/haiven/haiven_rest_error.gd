## A failed Haiven REST request returned by a GDScript transport.
##
## GDScript has no catchable exceptions, so transports return this value for a
## non-2xx response or a network failure. Generated REST methods pass it through
## unchanged. High-level clients use [member status_code] and [member code] for
## finite decisions and keep [member message] for diagnostics only.
## [member guidance] says what to do about it.
class_name HaivenRestError
extends RefCounted

const Guidance := preload("haiven_guidance_lookup.gd")
const ErrorGuidance := preload("haiven_error_guidance.gd")
const SdkErrorCode := preload("haiven_sdk_error_code.gd")

var status_code: int
var body: Variant
var code: String
var message: String
var retryable_override: Variant
var _surface: String
## The additive `reason` a refusal carried, such as `redirect_not_allowed`, or
## an empty String.
var reason: String
## What to do about the failure: the guidance for [member code] (and
## [member reason]), for the bare HTTP status when the response carried no
## error envelope, or `network.unreachable` when no response arrived. An
## unrecognised code gets the `unknown-code` guidance and keeps its value.
var guidance: ErrorGuidance


func _init(
	status: int,
	response_body: Variant = null,
	detail: String = "",
	can_retry: Variant = null,
	environment: String = "",
	sdk_code: String = "",
) -> void:
	status_code = status
	body = response_body
	_surface = Guidance.SURFACE_REST if sdk_code.is_empty() else Guidance.SURFACE_SDK
	code = _code_of(response_body) if sdk_code.is_empty() else sdk_code
	reason = _reason_of(response_body)
	retryable_override = can_retry
	message = detail if detail != "" else (
		"haiven: the request failed before receiving an HTTP response"
		if status == 0 else "haiven: the request failed with HTTP %d" % status
	)
	guidance = _guidance_for(environment)


## Whether repeating an idempotent request may succeed.
func is_retryable() -> bool:
	if retryable_override is bool:
		return retryable_override
	return status_code == 0 or status_code == 429 or status_code >= 500


## The default log line: `haiven[<code>]: <message> | next: <next_step> | <docs_url>`.
## A failure without a code is logged by its HTTP status.
func describe() -> String:
	var shown := code
	if shown.is_empty():
		shown = str(status_code) if status_code > 0 else SdkErrorCode.TRANSPORT_UNREACHABLE
	return Guidance.describe(shown, message, guidance)


## Recomputes [member guidance] with the docs of [param environment].
func set_environment(environment: String) -> void:
	guidance = _guidance_for(environment)


func _guidance_for(environment: String) -> ErrorGuidance:
	if not code.is_empty():
		return Guidance.lookup(_surface, code, reason, environment)
	if status_code > 0:
		return Guidance.lookup(Guidance.SURFACE_HTTP_STATUS, str(status_code), "", environment)
	return Guidance.lookup(Guidance.SURFACE_SDK, SdkErrorCode.TRANSPORT_UNREACHABLE, "", environment)


static func _reason_of(response_body: Variant) -> String:
	var decoded: Variant = _decoded(response_body)
	if decoded is Dictionary and decoded.get("reason") is String:
		return decoded["reason"]
	return ""


static func _code_of(response_body: Variant) -> String:
	var decoded: Variant = _decoded(response_body)
	if decoded is Dictionary and decoded.get("code") is String:
		return decoded["code"]
	return ""


static func _decoded(response_body: Variant) -> Variant:
	if response_body is String and response_body != "":
		# JSON.parse_string logs an engine error for an ordinary non-JSON HTTP
		# error body. Parse explicitly so text error responses remain quiet while
		# still exposing a structured server code when one exists.
		var json := JSON.new()
		if json.parse(response_body) != OK:
			return null
		return json.data
	return response_body
