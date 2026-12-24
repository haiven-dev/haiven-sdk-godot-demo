# A session-scoped view of HaivenChat: the GDScript counterpart of the .NET
# core's SessionChatChannelFilter, with the same rules.
#
# A P2P session has an automatic global chat by default.
# The game service returns its id as `chatChannelId` in the create and join
# replies, and host and guests get the same id. The host defines further global
# chats by posting `{"kind": "global", "key": "..."}` to
# `POST .../sessions/{session_id}/chats`. The 201 body and the roster's
# `globalChats` carry the key. `session.chat.declared` carries kind and the
# current members, and key when the chat is global. Players can also declare member chats that only
# the listed members read (the same route with `memberUserIds`,
# `session.chat.declared`, the roster's `memberChats`). A filter takes the
# `chatChannelId` of any of these. The filter sends on its channel and drops
# events for every other channel before the game sees them. It marks that
# channel open with
# `chat.channel.active`, because the server delivers `chat.typing` only to the
# users who have the channel open.
#
#     var session_chat := HaivenSessionChatChannelFilter.new(chat, created)
#     session_chat.message_received.connect(_on_session_message)
#     session_chat.send("gg")
#     session_chat.dispose()  # when the session ends
class_name HaivenSessionChatChannelFilter
extends RefCounted

# Preloaded by path, not the `HaivenChat` global; see haiven_session.gd.
const Chat := preload("haiven_chat.gd")

## `chat.message` on this session's channel.
signal message_received(message: Dictionary)

## `chat.message.updated` on this session's channel.
signal message_updated(message: Dictionary)

## `chat.message.deleted` on this session's channel.
signal message_deleted(message: Dictionary)

## `chat.typing` on this session's channel.
signal typing(payload: Dictionary)

var _chat: Chat
var _channel_id := ""
var _disposed := false


## Filters [param chat] to the channel of a session admission.
## [param admission] is the create or join reply, a game-defined global chat, or a member chat (a
## Dictionary with `chatChannelId`) or the channel id itself. Attach [param chat] to the session
## the create or join went through, and again to the one after every reconnect:
## the server refuses session-channel requests from any other socket with
## `not_channel_member`. An admission without a channel id fails an assert in a
## debug build; in a release build the filter is left disposed, so it hears
## nothing and sends nothing.
func _init(chat: Chat, admission: Variant) -> void:
	_chat = chat
	if admission is String:
		_channel_id = admission
	elif admission is Dictionary and admission.get("chatChannelId") is String:
		_channel_id = admission["chatChannelId"]
	assert(_channel_id != "", "haiven: the session chatChannelId is required")
	if _channel_id == "":
		_disposed = true
		return
	chat.message_received.connect(_on_message_received)
	chat.message_updated.connect(_on_message_updated)
	chat.message_deleted.connect(_on_message_deleted)
	chat.typing.connect(_on_typing)
	chat.set_active_channel(_channel_id)


## The channel returned by the session admission, or "" when it had none.
func channel_id() -> String:
	return _channel_id


## Whether [method dispose] ran, or the admission had no channel id.
func is_disposed() -> bool:
	return _disposed


## Sends a message to this session's channel. After [method dispose] it fails
## an assert in a debug build and returns null.
func send(content: String, parent_message_id: String = "") -> Chat.OutgoingMessage:
	assert(not _disposed, "haiven: the session chat filter is disposed")
	if _disposed:
		return null
	return _chat.send(_channel_id, content, parent_message_id)


## Sends typing state to this session's channel. After [method dispose] it
## fails an assert in a debug build and sends nothing.
func send_typing() -> void:
	assert(not _disposed, "haiven: the session chat filter is disposed")
	if not _disposed:
		_chat.send_typing(_channel_id)


## Stops listening to the chat and stops marking the channel open on later
## sessions. A new session means a new admission and a new filter.
func dispose() -> void:
	if _disposed:
		return
	_disposed = true
	_chat.message_received.disconnect(_on_message_received)
	_chat.message_updated.disconnect(_on_message_updated)
	_chat.message_deleted.disconnect(_on_message_deleted)
	_chat.typing.disconnect(_on_typing)
	_chat.clear_active_channel(_channel_id)


func _on_message_received(message: Dictionary) -> void:
	if message.get("channelId") == _channel_id:
		message_received.emit(message)


func _on_message_updated(message: Dictionary) -> void:
	if message.get("channelId") == _channel_id:
		message_updated.emit(message)


func _on_message_deleted(message: Dictionary) -> void:
	if message.get("channelId") == _channel_id:
		message_deleted.emit(message)


func _on_typing(payload: Dictionary) -> void:
	if payload.get("channelId") == _channel_id:
		typing.emit(payload)
