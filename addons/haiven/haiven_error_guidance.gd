## What to do about one error the SDK handed to the game.
##
## Every error the addon reports carries one: a [HaivenRestError], a handoff
## failure, a refused WebSocket reply or a reasoned close, and a configuration
## the SDK refused. [member id] is stable and safe to branch on, like an error
## code; [member next_step] is prose for a developer and free to change.
## Build one with [method HaivenGuidance.lookup].
class_name HaivenErrorGuidance
extends RefCounted

## The `fix-config` action: a value in the game's configuration is wrong.
const ACTION_FIX_CONFIG := "fix-config"
## The `sign-in-again` action: the player has to sign in again.
const ACTION_SIGN_IN_AGAIN := "sign-in-again"
## The `retry` action: retrying later may succeed.
const ACTION_RETRY := "retry"
## The `report` action: keep the code and report it, or update the SDK.
const ACTION_REPORT := "report"
## The `wait` action: something outside the game has to change first.
const ACTION_WAIT := "wait"

## The stable guidance id, such as `credential.refused`. Never re-spelled.
var id: String
## What to do next, in a sentence. Wording may change between releases.
var next_step: String
## An absolute https URL in the docs of the configured environment.
var docs_url: String
## What kind of action resolves the error: one of the `ACTION_*` values.
var action: String


func _init(
	guidance_id: String = "",
	guidance_next_step: String = "",
	guidance_docs_url: String = "",
	guidance_action: String = "",
) -> void:
	id = guidance_id
	next_step = guidance_next_step
	docs_url = guidance_docs_url
	action = guidance_action


## The guidance as `{id, next_step, docs_url, action}`, for logs and UI.
func to_dictionary() -> Dictionary:
	return {"id": id, "next_step": next_step, "docs_url": docs_url, "action": action}
