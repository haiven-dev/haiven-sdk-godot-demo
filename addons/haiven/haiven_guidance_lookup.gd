## Error guidance lookup and the default log line.
##
## Guidance is looked up by surface and code, never by message, from the table
## compiled into this addon, because a shipped game cannot fetch one. A code
## minted after this build keeps its value and gets the `unknown-code`
## guidance, so every error has a next step.
class_name HaivenGuidance
extends RefCounted

# Preloaded by path, not by class name, so a headless script run that has not
# imported the project still resolves them.
const Table := preload("haiven_guidance.gd")
const ErrorGuidance := preload("haiven_error_guidance.gd")

## A REST response that carried the `{code, message}` error envelope.
const SURFACE_REST := "rest"
## A REST response with no error envelope, looked up by its HTTP status.
const SURFACE_HTTP_STATUS := "http-status"
## A WebSocket reply or notice with an `error`.
const SURFACE_WS := "ws"
## A WebSocket close the server gave a reason for, as `<close code>:<reason>`.
const SURFACE_WS_CLOSE := "ws-close"
## A failure the SDK detected itself, with a code from [HaivenSdkErrorCode].
const SURFACE_SDK := "sdk"
## The guidance id every code this build does not list resolves to.
const FALLBACK := Table.FALLBACK


## The guidance for [param code] observed on [param surface]: the mapping for
## [param reason], then the one for the code, then `unknown-code`. Its docs URL
## is in the docs of [param environment] (the default environment when empty or
## unavailable). Never fails and never changes the code it was given.
static func lookup(
	surface: String, code: String, reason: String = "", environment: String = ""
) -> ErrorGuidance:
	var guidance_id := Table.lookup_id(surface, code, reason)
	var record: Dictionary = Table.RECORDS.get(guidance_id, Table.RECORDS[FALLBACK])
	return ErrorGuidance.new(
		String(record["id"]),
		String(record["next_step"]),
		docs_origin(environment) + String(record["docs"]),
		String(record["action"]),
	)


## The docs origin for [param environment], such as `https://docs.haiven.gg`.
## An unknown or unavailable environment uses the default environment's.
static func docs_origin(environment: String = "") -> String:
	var configured := preset(environment)
	if bool(configured.get("available", false)) and String(configured.get("docs_origin", "")) != "":
		return String(configured["docs_origin"])
	return String(preset(Table.DEFAULT_ENVIRONMENT).get("docs_origin", ""))


## The environment preset `{id, available, rest, realtime, sign_in, exchange,
## docs_origin, note}` for [param environment], or an empty Dictionary.
static func preset(environment: String) -> Dictionary:
	for candidate: Dictionary in Table.ENVIRONMENTS:
		if candidate["id"] == environment:
			return candidate.duplicate()
	return {}


## The ids of the sites a game can use today.
static func available_environments() -> PackedStringArray:
	var ids := PackedStringArray()
	for candidate: Dictionary in Table.ENVIRONMENTS:
		if candidate["available"]:
			ids.append(String(candidate["id"]))
	return ids


## The default log line:
## `haiven[<code>]: <message> | next: <next_step> | <docs_url>`.
static func describe(code: String, message: String, guidance: ErrorGuidance) -> String:
	return "haiven[%s]: %s | next: %s | %s" % [code, message, guidance.next_step, guidance.docs_url]
