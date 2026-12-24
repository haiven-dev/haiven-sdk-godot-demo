## A game's Haiven configuration, validated when it is constructed.
##
## A game keeps the `environment` value from the config it downloads in Studio at
## https://haiven.gg, plus its integration. The addon derives the REST,
## realtime, sign-in and exchange URLs from that config. An explicit
## `api_base_url` overrides those URLs for mirrors and proxies, and the other
## three URLs follow its origin.
## Studio's config download for Godot is `haiven.cfg`, a [ConfigFile] with a
## `[haiven]` section; [method load_file] reads it.
## [codeblock]
## var config := HaivenConfig.load_file()  # res://haiven.cfg
## # or, in code:
## var config := HaivenConfig.new({
##     "environment": "<from Studio>", # keep the value from the Studio download at https://haiven.gg
##     "integration_id": "your-integration-id",
## })
## if not config.is_valid():
##     return  # config.error_code says why; the log line says what to do.
## var handoff := HaivenHandoff.new(config.handoff_options(), tokens)
## [/codeblock]
## Validation makes no network request. GDScript has no exceptions, so a
## refused configuration sets [member error_code] to a [HaivenSdkErrorCode]
## value, sets [member guidance], and logs the default guidance line as a
## warning. Branch on [member error_code], never on [member error_message].
class_name HaivenConfig
extends RefCounted

const Guidance := preload("haiven_guidance_lookup.gd")
const ErrorGuidance := preload("haiven_error_guidance.gd")
const SdkErrorCode := preload("haiven_sdk_error_code.gd")
const Table := preload("haiven_guidance.gd")
const HttpTransport := preload("haiven_http_transport.gd")

## The Godot default sign-in redirect, a literal loopback address that
## [HaivenLoopbackReceiver] listens on.
const DEFAULT_REDIRECT_URI := "http://127.0.0.1:47620/haiven/callback"
## The environment used when the configuration names none.
const DEFAULT_ENVIRONMENT := Table.DEFAULT_ENVIRONMENT

## Where Studio's Godot config download goes in a project.
const DEFAULT_CONFIG_PATH := "res://haiven.cfg"
## The [ConfigFile] section that holds the setup keys.
const CONFIG_SECTION := "haiven"
## The setup keys a configuration reads. `environment_id` is the same value as
## `integration_id`. Either key supplies it. `integration_id` is not removed.
const KEYS: PackedStringArray = ["environment", "environment_id", "integration_id", "redirect_uri", "app_id", "api_base_url"]

const _API_VERSION := "/v0"
const _Self := preload("haiven_config.gd")

# Why the configuration may be empty, added to a missing-integration refusal.
var _missing_source := ""
# The api_base_url as given, so a refused configuration can hand its keys on.
var _api_base_url := ""

## The value from the config you download in Studio at https://haiven.gg. Do not change it.
var environment := ""
## The public environment id from Studio. [member integration_id] is the same value.
var environment_id: String:
	get:
		return integration_id
	set(value):
		integration_id = value
## Alias of [member environment_id]. The same value. Not removed.
var integration_id := ""
## The sign-in redirect registered on the integration.
var redirect_uri := ""
## The app id from Studio, for calls that name the app; may be empty. It is the
## app UUID in a Studio address.
var app_id := ""
## The REST root, including `/v0`.
var rest_url := ""
## The realtime socket URL.
var realtime_url := ""
## The first-party sign-in page the handoff opens.
var sign_in_url := ""
## The handoff exchange endpoint.
var exchange_url := ""
## Empty when the configuration is valid, otherwise a [HaivenSdkErrorCode] value.
var error_code := ""
## A human-readable reason for [member error_code]. Free to change.
var error_message := ""
## What to do about [member error_code]; null when the configuration is valid.
var guidance: ErrorGuidance = null


## Reads the canonical setup keys: `environment`, `integration_id` or
## `environment_id` (the same value; both must match when set),
## `redirect_uri`, `app_id` and `api_base_url`. `environment` defaults to
## [constant DEFAULT_ENVIRONMENT] and `redirect_uri` to
## [constant DEFAULT_REDIRECT_URI]. Other keys are ignored.
## [param missing_source], when set, says why the keys may be absent, and is
## added to a `config_missing_integration_id` message.
func _init(config: Dictionary = {}, missing_source: String = "") -> void:
	_missing_source = missing_source
	environment = _text(config, "environment")
	if environment.is_empty():
		environment = DEFAULT_ENVIRONMENT
	var saw_legacy := _has_text(config, "integration_id")
	var saw_canonical := _has_text(config, "environment_id")
	var legacy := _text(config, "integration_id")
	var canonical := _text(config, "environment_id")
	if saw_legacy and saw_canonical and legacy != canonical:
		redirect_uri = _text(config, "redirect_uri")
		if redirect_uri.is_empty():
			redirect_uri = DEFAULT_REDIRECT_URI
		app_id = _text(config, "app_id")
		_api_base_url = _text(config, "api_base_url")
		_refuse(
			SdkErrorCode.CONFIG_MISSING_INTEGRATION_ID,
			"environment_id and integration_id must match.",
		)
		return
	if saw_legacy:
		integration_id = legacy
	elif saw_canonical:
		integration_id = canonical
	redirect_uri = _text(config, "redirect_uri")
	if redirect_uri.is_empty():
		redirect_uri = DEFAULT_REDIRECT_URI
	app_id = _text(config, "app_id")
	_api_base_url = _text(config, "api_base_url")
	_validate(_api_base_url)


## Reads the text of a `haiven.cfg` file (Studio's Godot config download)
## into the canonical setup keys, for [method _init]. It checks only the file's
## shape and leaves validation to construction. Keys it does not know, and
## other sections, are ignored, so a newer file still loads. Returns
## `{ok: true, config}`, or `{ok: false, error, message}` where `error` is
## `config_file_malformed` for text [ConfigFile] cannot parse or
## `config_value_not_string` for a key whose value is not a String.
static func parse_config(text: String) -> Dictionary:
	var file := ConfigFile.new()
	var parsed := file.parse(text)
	if parsed != OK:
		return {
			"ok": false,
			"error": "config_file_malformed",
			"message": "haiven.cfg is not a valid ConfigFile (error %d)." % parsed,
		}
	var config := {}
	for key in KEYS:
		if not file.has_section_key(CONFIG_SECTION, key):
			continue
		var value: Variant = file.get_value(CONFIG_SECTION, key)
		if value == null:
			continue
		if not value is String:
			return {
				"ok": false,
				"error": "config_value_not_string",
				"message": "haiven.cfg: %s must be a string." % key,
			}
		config[key] = value
	return {"ok": true, "config": config}


## Reads and validates the `haiven.cfg` at [param path], through
## [method parse_config] and [method _init]. A file that is missing or that
## [method parse_config] refuses reads as empty, so it is refused with
## `config_missing_integration_id`, and [member error_message] says why.
static func load_file(path: String = DEFAULT_CONFIG_PATH) -> HaivenConfig:
	if not FileAccess.file_exists(path):
		return _Self.new({}, "No Haiven config at %s." % path)
	var parsed := parse_config(FileAccess.get_file_as_string(path))
	if not parsed["ok"]:
		return _Self.new({}, String(parsed["message"]))
	return _Self.new(parsed["config"])


## Whether the configuration was accepted.
func is_valid() -> bool:
	return error_code.is_empty()


## The default log line for the refusal, or an empty String when valid.
func describe_error() -> String:
	if is_valid():
		return ""
	return Guidance.describe(error_code, error_message, guidance)


## The options [HaivenHandoff] takes: `entry_url`, `exchange_url`,
## `integration_id`, `redirect_url` and `environment`. A refused configuration
## has no URLs, so it returns its setup keys instead (`environment`,
## `integration_id`, `redirect_uri`, `app_id` and `api_base_url`), and the
## handoff fails every call with this configuration's [member error_code].
func handoff_options() -> Dictionary:
	if not is_valid():
		return {
			"environment": environment,
			"integration_id": integration_id,
			"redirect_uri": redirect_uri,
			"app_id": app_id,
			"api_base_url": _api_base_url,
		}
	return {
		"entry_url": sign_in_url,
		"exchange_url": exchange_url,
		"integration_id": integration_id,
		"redirect_url": redirect_uri,
		"environment": environment,
	}


## A [HaivenHttpTransport] for this configuration's REST root, app id and
## environment, whose docs origin every [HaivenRestError]'s guidance uses. Add
## it to the scene tree before requesting. [param options] are the transport's
## own. A refused configuration yields a transport that refuses every request
## with a [HaivenRestError] whose `code` is this configuration's
## [member error_code] and whose guidance is [member guidance].
func http_transport(token_source: Callable = Callable(), options: Dictionary = {}) -> Node:
	var merged := options.duplicate()
	merged["environment"] = environment
	var transport := HttpTransport.new(rest_url, app_id, token_source, merged)
	if not is_valid():
		transport._refuse_configuration(error_code, error_message, guidance)
	return transport


## The resolved configuration as a Dictionary, URLs included.
func to_dictionary() -> Dictionary:
	return {
		"environment": environment,
		"integration_id": integration_id,
		"redirect_uri": redirect_uri,
		"app_id": app_id,
		"rest": rest_url,
		"realtime": realtime_url,
		"sign_in": sign_in_url,
		"exchange": exchange_url,
	}


func _validate(api_base_url: String) -> void:
	var selected := Guidance.preset(environment)
	if selected.is_empty():
		_refuse(
			SdkErrorCode.CONFIG_ENVIRONMENT_UNKNOWN,
			'The config value "%s" is not one this SDK accepts. Download the config again from Studio at https://haiven.gg and do not change it.' % environment,
		)
		return
	if not selected["available"]:
		_refuse(
			SdkErrorCode.ENVIRONMENT_NOT_AVAILABLE,
			"This Haiven site is not available to games yet. Use the config from Studio at https://haiven.gg.",
		)
		return
	if integration_id.strip_edges().is_empty():
		_refuse(
			SdkErrorCode.CONFIG_MISSING_INTEGRATION_ID,
			("environment_id or integration_id is required. " + _missing_source).strip_edges(),
		)
		return
	if _is_localhost_redirect(redirect_uri):
		_refuse(
			SdkErrorCode.REDIRECT_URI_LOCALHOST,
			"redirect_uri must use the literal loopback address 127.0.0.1, not localhost.",
		)
		return
	if api_base_url.is_empty():
		rest_url = String(selected["rest"])
		realtime_url = String(selected["realtime"])
		sign_in_url = String(selected["sign_in"])
		exchange_url = String(selected["exchange"])
		return
	var rest := api_base_url.rstrip("/")
	var authority := rest.trim_prefix("https://").get_slice("/", 0)
	if (
		not rest.begins_with("https://")
		or not rest.ends_with(_API_VERSION)
		or rest.contains("?")
		or rest.contains("#")
		or rest.contains("\\")
		or authority.is_empty()
		or authority.contains("@")
		or _has_space_or_control(rest)
	):
		_refuse(
			SdkErrorCode.CONFIG_INVALID_BASE_URL,
			"api_base_url must be an https URL ending in /v0, with no query or fragment.",
		)
		return
	var origin := rest.left(rest.length() - _API_VERSION.length())
	rest_url = rest
	realtime_url = "wss://%s%s/ws" % [origin.trim_prefix("https://"), _API_VERSION]
	sign_in_url = origin + "/connect/game"
	exchange_url = rest + "/auth/handoff/exchange"


func _refuse(code: String, message: String) -> void:
	error_code = code
	error_message = message
	guidance = Guidance.lookup(Guidance.SURFACE_SDK, code, "", environment)
	push_warning(describe_error())


static func _is_localhost_redirect(uri: String) -> bool:
	var lowered := uri.to_lower()
	if not lowered.begins_with("http://"):
		return false
	var authority := lowered.trim_prefix("http://").get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	var host := authority.get_slice("@", authority.get_slice_count("@") - 1).get_slice(":", 0)
	return host == "localhost" or host == "localhost."


static func _has_space_or_control(value: String) -> bool:
	for index in value.length():
		if value.unicode_at(index) <= 0x20 or value.unicode_at(index) == 0x7f:
			return true
	return false


static func _has_text(config: Dictionary, key: String) -> bool:
	return config.has(key) and config[key] != null


static func _text(config: Dictionary, key: String) -> String:
	var value: Variant = config.get(key)
	if value == null:
		return ""
	return str(value).strip_edges()
