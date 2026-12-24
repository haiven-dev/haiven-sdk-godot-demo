# Generated from the published Haiven contract schemas — do not edit by hand.
#
# The values are the `x-extensible-enum` published for this vocabulary in the
# Haiven contract schemas.
#
# The set is open: an unrecognised value is one this binding predates, not an
# invalid one. Never reject on it.

extends RefCounted
## Registered SdkErrorCode wire values and recognition helper.
class_name HaivenSdkErrorCode

## The registered `config_missing_integration_id` wire value.
const CONFIG_MISSING_INTEGRATION_ID: String = "config_missing_integration_id"
## The registered `config_invalid_base_url` wire value.
const CONFIG_INVALID_BASE_URL: String = "config_invalid_base_url"
## The registered `config_environment_unknown` wire value.
const CONFIG_ENVIRONMENT_UNKNOWN: String = "config_environment_unknown"
## The registered `environment_not_available` wire value.
const ENVIRONMENT_NOT_AVAILABLE: String = "environment_not_available"
## The registered `redirect_uri_localhost` wire value.
const REDIRECT_URI_LOCALHOST: String = "redirect_uri_localhost"
## The registered `redirect_port_in_use` wire value.
const REDIRECT_PORT_IN_USE: String = "redirect_port_in_use"
## The registered `login_cancelled` wire value.
const LOGIN_CANCELLED: String = "login_cancelled"
## The registered `login_timeout` wire value.
const LOGIN_TIMEOUT: String = "login_timeout"
## The registered `callback_not_delivered` wire value.
const CALLBACK_NOT_DELIVERED: String = "callback_not_delivered"
## The registered `state_mismatch` wire value.
const STATE_MISMATCH: String = "state_mismatch"
## The registered `invalid_credential` wire value.
const INVALID_CREDENTIAL: String = "invalid_credential"
## The registered `realtime_opened_before_connect` wire value.
const REALTIME_OPENED_BEFORE_CONNECT: String = "realtime_opened_before_connect"
## The registered `main_thread_required` wire value.
const MAIN_THREAD_REQUIRED: String = "main_thread_required"
## The registered `transport_unreachable` wire value.
const TRANSPORT_UNREACHABLE: String = "transport_unreachable"
## The SDK cannot identify the game because its environment ID is missing or invalid.
const CONFIG_INVALID_ENVIRONMENT_ID: String = "config_invalid_environment_id"

const _REGISTERED := {
	CONFIG_MISSING_INTEGRATION_ID: true,
	CONFIG_INVALID_BASE_URL: true,
	CONFIG_ENVIRONMENT_UNKNOWN: true,
	ENVIRONMENT_NOT_AVAILABLE: true,
	REDIRECT_URI_LOCALHOST: true,
	REDIRECT_PORT_IN_USE: true,
	LOGIN_CANCELLED: true,
	LOGIN_TIMEOUT: true,
	CALLBACK_NOT_DELIVERED: true,
	STATE_MISMATCH: true,
	INVALID_CREDENTIAL: true,
	REALTIME_OPENED_BEFORE_CONNECT: true,
	MAIN_THREAD_REQUIRED: true,
	TRANSPORT_UNREACHABLE: true,
	CONFIG_INVALID_ENVIRONMENT_ID: true,
}

## Whether this binding was compiled knowing the value. Never a parse gate.
static func is_recognised(value: String) -> bool:
	return _REGISTERED.has(value)
