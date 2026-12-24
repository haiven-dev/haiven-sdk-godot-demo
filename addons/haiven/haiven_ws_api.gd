# Generated from the public Haiven gaming WebSocket API v0 AsyncAPI
# description. Do not edit by hand.
#
# Typed requests and event routing over HaivenSession. Payloads stay
# Dictionaries; the contract type each one follows is recorded in REQUESTS and
# EVENT_PAYLOADS. Wire it with:
#
#     var ws := HaivenWsApi.new(session.send)
#     session.event_received.connect(ws.dispatch)
class_name HaivenWsApi
extends RefCounted

## `account.identity.link.failed`: a server event.
const ACCOUNT_IDENTITY_LINK_FAILED := "account.identity.link.failed"
## `account.identity.linked`: a server event.
const ACCOUNT_IDENTITY_LINKED := "account.identity.linked"
## `agegate.updated`: a server event.
const AGEGATE_UPDATED := "agegate.updated"
## `chat.channel`: a server event.
const CHAT_CHANNEL := "chat.channel"
## `chat.channel.active`: a client request.
const CHAT_CHANNEL_ACTIVE := "chat.channel.active"
## `chat.channel.deleted`: a server event.
const CHAT_CHANNEL_DELETED := "chat.channel.deleted"
## `chat.channel.removed`: a server event.
const CHAT_CHANNEL_REMOVED := "chat.channel.removed"
## `chat.channel.updated`: a server event.
const CHAT_CHANNEL_UPDATED := "chat.channel.updated"
## `chat.community.deleted`: a server event.
const CHAT_COMMUNITY_DELETED := "chat.community.deleted"
## `chat.community.member.joined`: a server event.
const CHAT_COMMUNITY_MEMBER_JOINED := "chat.community.member.joined"
## `chat.community.member.left`: a server event.
const CHAT_COMMUNITY_MEMBER_LEFT := "chat.community.member.left"
## `chat.community.updated`: a server event.
const CHAT_COMMUNITY_UPDATED := "chat.community.updated"
## `chat.dm.left`: a server event.
const CHAT_DM_LEFT := "chat.dm.left"
## `chat.dm.new`: a server event.
const CHAT_DM_NEW := "chat.dm.new"
## `chat.edit`: a client request, the reply to a request.
const CHAT_EDIT := "chat.edit"
## `chat.message`: a server event.
const CHAT_MESSAGE := "chat.message"
## `chat.message.deleted`: a server event.
const CHAT_MESSAGE_DELETED := "chat.message.deleted"
## `chat.message.moderated`: a server event.
const CHAT_MESSAGE_MODERATED := "chat.message.moderated"
## `chat.message.reaction`: a server event.
const CHAT_MESSAGE_REACTION := "chat.message.reaction"
## `chat.message.updated`: a server event.
const CHAT_MESSAGE_UPDATED := "chat.message.updated"
## `chat.send`: a client request, the reply to a request.
const CHAT_SEND := "chat.send"
## `chat.typing`: a client request, a server event.
const CHAT_TYPING := "chat.typing"
## `entitlements.updated`: a server event.
const ENTITLEMENTS_UPDATED := "entitlements.updated"
## `friends.removed`: a server event.
const FRIENDS_REMOVED := "friends.removed"
## `friends.request.accepted`: a server event.
const FRIENDS_REQUEST_ACCEPTED := "friends.request.accepted"
## `friends.request.new`: a server event.
const FRIENDS_REQUEST_NEW := "friends.request.new"
## `motd`: a server event.
const MOTD := "motd"
## `notifications.delete`: a server event.
const NOTIFICATIONS_DELETE := "notifications.delete"
## `notifications.get`: a client request, the reply to a request.
const NOTIFICATIONS_GET := "notifications.get"
## `notifications.list`: a client request, the reply to a request.
const NOTIFICATIONS_LIST := "notifications.list"
## `notifications.list.unread`: a client request, the reply to a request.
const NOTIFICATIONS_LIST_UNREAD := "notifications.list.unread"
## `notifications.new`: a server event.
const NOTIFICATIONS_NEW := "notifications.new"
## `notifications.read`: a client request, the reply to a request.
const NOTIFICATIONS_READ := "notifications.read"
## `notifications.update`: a client request, the reply to a request.
const NOTIFICATIONS_UPDATE := "notifications.update"
## `p2p.ice.servers`: a client request, the reply to a request.
const P2P_ICE_SERVERS := "p2p.ice.servers"
## `p2p.signal`: a client request, the reply to a request.
const P2P_SIGNAL := "p2p.signal"
## `p2p.signal.ack`: a client request, the reply to a request, a server event.
const P2P_SIGNAL_ACK := "p2p.signal.ack"
## `p2p.signal.received`: a server event.
const P2P_SIGNAL_RECEIVED := "p2p.signal.received"
## `ping`: a client request.
const PING := "ping"
## `pong`: the reply to a request.
const PONG := "pong"
## `presence.updated`: a server event.
const PRESENCE_UPDATED := "presence.updated"
## `session.chat.declared`: a server event.
const SESSION_CHAT_DECLARED := "session.chat.declared"
## `session.closed`: a server event.
const SESSION_CLOSED := "session.closed"
## `session.member.joined`: a server event.
const SESSION_MEMBER_JOINED := "session.member.joined"
## `session.member.left`: a server event.
const SESSION_MEMBER_LEFT := "session.member.left"
## `session.peer.connected`: a client request, the reply to a request.
const SESSION_PEER_CONNECTED := "session.peer.connected"
## `session.resume`: a client request, the reply to a request.
const SESSION_RESUME := "session.resume"
## `session.updated`: a server event.
const SESSION_UPDATED := "session.updated"

## Server events by wire type, with the contract type of each payload.
const EVENT_PAYLOADS := {
	"account.identity.link.failed": "V0.AccountIdentityLinkFailed",
	"account.identity.linked": "V0.AccountIdentityLinked",
	"agegate.updated": "V0.AgegateUpdated",
	"chat.channel": "V0.ChatChannel",
	"chat.channel.deleted": "V0.ChatChannel",
	"chat.channel.removed": "V0.ChatChannelRemoved",
	"chat.channel.updated": "V0.ChatChannel",
	"chat.community.deleted": "V0.ChatCommunityDeleted",
	"chat.community.member.joined": "V0.ChatCommunityMember",
	"chat.community.member.left": "V0.ChatCommunityMember",
	"chat.community.updated": "V0.ChatCommunityUpdate",
	"chat.dm.left": "V0.ChatDm",
	"chat.dm.new": "V0.ChatDm",
	"chat.message": "V0.ChatMessage",
	"chat.message.deleted": "V0.ChatMessage",
	"chat.message.moderated": "V0.ChatMessageModerated",
	"chat.message.reaction": "V0.ChatMessageReaction",
	"chat.message.updated": "V0.ChatMessage",
	"chat.typing": "V0.ChatTyping",
	"entitlements.updated": "V0.EntitlementsUpdated",
	"friends.removed": "V0.FriendRemoved",
	"friends.request.accepted": "V0.FriendRelationship",
	"friends.request.new": "V0.FriendRequest",
	"motd": "V0.Motd",
	"notifications.delete": "V0.NotificationDelete",
	"notifications.new": "V0.Notification",
	"p2p.signal.ack": "V0.P2pSignalAckEvent",
	"p2p.signal.received": "V0.P2pSignalReceived",
	"presence.updated": "V0.Presence",
	"session.chat.declared": "V0.SessionChatDeclared",
	"session.closed": "V0.SessionClosed",
	"session.member.joined": "V0.SessionMemberJoined",
	"session.member.left": "V0.SessionMemberLeft",
	"session.updated": "V0.SessionUpdated",
}

## Client requests by wire type: payload, reply type, and reply payload contract types.
const REQUESTS := {
	"chat.channel.active": {"payload": "V0.ChatActiveChannel", "reply_type": "", "reply_payload": ""},
	"chat.edit": {"payload": "V0.ChatEditRequest", "reply_type": "chat.edit", "reply_payload": "V0.ChatMessageSubmission"},
	"chat.send": {"payload": "V0.ChatSendRequest", "reply_type": "chat.send", "reply_payload": "V0.ChatMessageSubmission"},
	"chat.typing": {"payload": "V0.ChatTyping", "reply_type": "", "reply_payload": ""},
	"notifications.get": {"payload": "V0.NotificationGetRequest", "reply_type": "notifications.get", "reply_payload": "V0.Notification"},
	"notifications.list": {"payload": "", "reply_type": "notifications.list", "reply_payload": "V0.NotificationList"},
	"notifications.list.unread": {"payload": "", "reply_type": "notifications.list.unread", "reply_payload": "V0.NotificationList"},
	"notifications.read": {"payload": "V0.NotificationReadRequest", "reply_type": "notifications.read", "reply_payload": ""},
	"notifications.update": {"payload": "V0.NotificationUpdateRequest", "reply_type": "notifications.update", "reply_payload": "V0.Notification"},
	"p2p.ice.servers": {"payload": "", "reply_type": "p2p.ice.servers", "reply_payload": "V0.P2pIceServersReply"},
	"p2p.signal": {"payload": "V0.P2pSignal", "reply_type": "p2p.signal", "reply_payload": ""},
	"p2p.signal.ack": {"payload": "V0.P2pSignalAck", "reply_type": "p2p.signal.ack", "reply_payload": ""},
	"session.peer.connected": {"payload": "V0.SessionPeerConnected", "reply_type": "session.peer.connected", "reply_payload": ""},
	"session.resume": {"payload": "V0.SessionResumeRequest", "reply_type": "session.resume", "reply_payload": "V0.SessionResumeReply"},
	"ping": {"payload": "", "reply_type": "pong", "reply_payload": ""},
}

var _send: Callable
var _handlers := {}


## send is HaivenSession.send, or anything with its (type, payload) -> Dictionary shape.
func _init(send: Callable) -> void:
	_send = send


## Sends `chat.channel.active`. Answered only when refused, with an error code.
## Schema: chat-active-channel/v0
## Error codes (open: an unlisted code is still possible): age_assurance_unavailable, age_verification_required, child_lite_access_available, forbidden, internal_error, invalid_payload, jurisdiction_prohibited, not_channel_member, own_age_verification_required, parental_consent_required, player_opt_in_required.
func chat_channel_active(payload: Dictionary) -> Dictionary:
	return _send.call("chat.channel.active", payload)


## Sends `chat.edit`. Answered by `chat.edit` (V0.ChatMessageSubmission), or refused with an error code. Fans out `chat.message.updated`.
## Schema: chat-edit-request/v0
## Error codes (open: an unlisted code is still possible): age_assurance_unavailable, age_verification_required, child_lite_access_available, emoji_not_owned, forbidden, internal_error, invalid_emoji, invalid_payload, jurisdiction_prohibited, message_not_found, own_age_verification_required, parental_consent_required, player_opt_in_required.
func chat_edit(payload: Dictionary) -> Dictionary:
	return _send.call("chat.edit", payload)


## Sends `chat.send`. Answered by `chat.send` (V0.ChatMessageSubmission), or refused with an error code. Fans out `chat.message`.
## Schema: chat-send-request/v0
## Error codes (open: an unlisted code is still possible): age_assurance_unavailable, age_verification_required, child_lite_access_available, client_message_id_conflict, client_message_id_invalid, content_required, content_too_long, emoji_not_owned, forbidden, internal_error, invalid_channel_id, invalid_emoji, invalid_parent_message_id, invalid_payload, jurisdiction_prohibited, not_channel_member, own_age_verification_required, parental_consent_required, player_opt_in_required.
func chat_send(payload: Dictionary) -> Dictionary:
	return _send.call("chat.send", payload)


## Sends `chat.typing`. Answered only when refused, with an error code. Fans out `chat.typing`.
## Schema: chat-typing/v0
## Error codes (open: an unlisted code is still possible): age_assurance_unavailable, age_verification_required, child_lite_access_available, forbidden, internal_error, invalid_payload, jurisdiction_prohibited, not_channel_member, own_age_verification_required, parental_consent_required, player_opt_in_required.
func chat_typing(payload: Dictionary) -> Dictionary:
	return _send.call("chat.typing", payload)


## Sends `notifications.get`. Answered by `notifications.get` (V0.Notification), or refused with an error code.
## Schema: notification-get-request/v0
## Error codes (open: an unlisted code is still possible): db_failed, internal_error, invalid_payload.
func notifications_get(payload: Dictionary) -> Dictionary:
	return _send.call("notifications.get", payload)


## Sends `notifications.list`. Answered by `notifications.list` (V0.NotificationList), or refused with an error code.
## Error codes (open: an unlisted code is still possible): db_failed, internal_error, invalid_payload.
func notifications_list() -> Dictionary:
	return _send.call("notifications.list", null)


## Sends `notifications.list.unread`. Answered by `notifications.list.unread` (V0.NotificationList), or refused with an error code.
## Error codes (open: an unlisted code is still possible): db_failed, internal_error, invalid_payload.
func notifications_list_unread() -> Dictionary:
	return _send.call("notifications.list.unread", null)


## Sends `notifications.read`. Answered by `notifications.read`, or refused with an error code.
## Schema: notification-read-request/v0
## Error codes (open: an unlisted code is still possible): db_failed, internal_error, invalid_payload.
func notifications_read(payload: Dictionary) -> Dictionary:
	return _send.call("notifications.read", payload)


## Sends `notifications.update`. Answered by `notifications.update` (V0.Notification), or refused with an error code.
## Schema: notification-update-request/v0
## Error codes (open: an unlisted code is still possible): db_failed, internal_error, invalid_payload.
func notifications_update(payload: Dictionary) -> Dictionary:
	return _send.call("notifications.update", payload)


## Sends `p2p.ice.servers`. Answered by `p2p.ice.servers` (V0.P2pIceServersReply), or refused with an error code.
## Error codes (open: an unlisted code is still possible): internal_error, rate_limited, relay_unavailable, session_not_found.
func p2p_ice_servers() -> Dictionary:
	return _send.call("p2p.ice.servers", null)


## Sends `p2p.signal`. Answered by `p2p.signal`, or refused with an error code.
## Schema: p2p-signal/v0
## Error codes (open: an unlisted code is still possible): internal_error, invalid_payload, peer_not_in_session, rate_limited, session_not_found.
func p2p_signal(payload: Dictionary) -> Dictionary:
	return _send.call("p2p.signal", payload)


## Sends `p2p.signal.ack`. Answered by `p2p.signal.ack`, or refused with an error code. Fans out `p2p.signal.ack`.
## Schema: p2p-signal-ack/v0
## Error codes (open: an unlisted code is still possible): internal_error, invalid_payload, peer_not_in_session, rate_limited, session_not_found.
func p2p_signal_ack(payload: Dictionary) -> Dictionary:
	return _send.call("p2p.signal.ack", payload)


## Sends `session.peer.connected`. Answered by `session.peer.connected`, or refused with an error code.
## Schema: session-peer-connected/v0
## Error codes (open: an unlisted code is still possible): internal_error, invalid_payload, rate_limited, session_not_found.
func session_peer_connected(payload: Dictionary) -> Dictionary:
	return _send.call("session.peer.connected", payload)


## Sends `session.resume`. Answered by `session.resume` (V0.SessionResumeReply), or refused with an error code.
## Schema: session-resume-request/v0
## Error codes (open: an unlisted code is still possible): internal_error, invalid_payload, rate_limited, session_not_found.
func session_resume(payload: Dictionary) -> Dictionary:
	return _send.call("session.resume", payload)


## Sends `ping`. Answered by `pong`, or refused with an error code.
## Error codes (open: an unlisted code is still possible): rate_limited.
func transport_ping() -> Dictionary:
	return _send.call("ping", null)


## Subscribes handler(payload, frame) to one event type.
func on_event(type: String, handler: Callable) -> void:
	if not _handlers.has(type):
		_handlers[type] = []
	_handlers[type].append(handler)


func off_event(type: String, handler: Callable) -> void:
	if _handlers.has(type):
		_handlers[type].erase(handler)


## `account.identity.link.failed`, carrying V0.AccountIdentityLinkFailed.
## Schema: account-identity-link-failed/v0
func on_account_identity_link_failed(handler: Callable) -> void:
	on_event("account.identity.link.failed", handler)


## `account.identity.linked`, carrying V0.AccountIdentityLinked.
## Schema: account-identity-linked/v0
func on_account_identity_linked(handler: Callable) -> void:
	on_event("account.identity.linked", handler)


## `agegate.updated`, carrying V0.AgegateUpdated.
## Schema: agegate-updated/v0
func on_agegate_updated(handler: Callable) -> void:
	on_event("agegate.updated", handler)


## `chat.channel`, carrying V0.ChatChannel.
## Schema: chat-channel/v0
func on_chat_channel(handler: Callable) -> void:
	on_event("chat.channel", handler)


## `chat.channel.deleted`, carrying V0.ChatChannel.
## Schema: chat-channel/v0
func on_chat_channel_deleted(handler: Callable) -> void:
	on_event("chat.channel.deleted", handler)


## `chat.channel.removed`, carrying V0.ChatChannelRemoved.
## Schema: chat-channel-removed/v0
func on_chat_channel_removed(handler: Callable) -> void:
	on_event("chat.channel.removed", handler)


## `chat.channel.updated`, carrying V0.ChatChannel.
## Schema: chat-channel/v0
func on_chat_channel_updated(handler: Callable) -> void:
	on_event("chat.channel.updated", handler)


## `chat.community.deleted`, carrying V0.ChatCommunityDeleted.
## Schema: chat-community-deleted/v0
func on_chat_community_deleted(handler: Callable) -> void:
	on_event("chat.community.deleted", handler)


## `chat.community.member.joined`, carrying V0.ChatCommunityMember.
## Schema: chat-community-member/v0
func on_chat_community_member_joined(handler: Callable) -> void:
	on_event("chat.community.member.joined", handler)


## `chat.community.member.left`, carrying V0.ChatCommunityMember.
## Schema: chat-community-member/v0
func on_chat_community_member_left(handler: Callable) -> void:
	on_event("chat.community.member.left", handler)


## `chat.community.updated`, carrying V0.ChatCommunityUpdate.
## Schema: chat-community-update/v0
func on_chat_community_updated(handler: Callable) -> void:
	on_event("chat.community.updated", handler)


## `chat.dm.left`, carrying V0.ChatDm.
## Schema: chat-dm/v0
func on_chat_dm_left(handler: Callable) -> void:
	on_event("chat.dm.left", handler)


## `chat.dm.new`, carrying V0.ChatDm.
## Schema: chat-dm/v0
func on_chat_dm_new(handler: Callable) -> void:
	on_event("chat.dm.new", handler)


## `chat.message`, carrying V0.ChatMessage.
## Schema: chat-message/v0
func on_chat_message(handler: Callable) -> void:
	on_event("chat.message", handler)


## `chat.message.deleted`, carrying V0.ChatMessage.
## Schema: chat-message/v0
func on_chat_message_deleted(handler: Callable) -> void:
	on_event("chat.message.deleted", handler)


## `chat.message.moderated`, carrying V0.ChatMessageModerated.
## Schema: chat-message-moderated/v0
func on_chat_message_moderated(handler: Callable) -> void:
	on_event("chat.message.moderated", handler)


## `chat.message.reaction`, carrying V0.ChatMessageReaction.
## Schema: chat-message-reaction/v0
func on_chat_message_reaction(handler: Callable) -> void:
	on_event("chat.message.reaction", handler)


## `chat.message.updated`, carrying V0.ChatMessage.
## Schema: chat-message/v0
func on_chat_message_updated(handler: Callable) -> void:
	on_event("chat.message.updated", handler)


## `chat.typing`, carrying V0.ChatTyping.
## Schema: chat-typing/v0
func on_chat_typing(handler: Callable) -> void:
	on_event("chat.typing", handler)


## `entitlements.updated`, carrying V0.EntitlementsUpdated.
## Schema: entitlements-updated/v0
func on_entitlements_updated(handler: Callable) -> void:
	on_event("entitlements.updated", handler)


## `friends.removed`, carrying V0.FriendRemoved.
## Schema: friend-removed/v0
func on_friends_removed(handler: Callable) -> void:
	on_event("friends.removed", handler)


## `friends.request.accepted`, carrying V0.FriendRelationship.
## Schema: friend-relationship/v0
func on_friends_request_accepted(handler: Callable) -> void:
	on_event("friends.request.accepted", handler)


## `friends.request.new`, carrying V0.FriendRequest.
## Schema: friend-request/v0
func on_friends_request_new(handler: Callable) -> void:
	on_event("friends.request.new", handler)


## `motd`, carrying V0.Motd.
## Schema: motd/v0
func on_motd(handler: Callable) -> void:
	on_event("motd", handler)


## `notifications.delete`, carrying V0.NotificationDelete.
## Schema: notification-delete/v0
func on_notifications_delete(handler: Callable) -> void:
	on_event("notifications.delete", handler)


## `notifications.new`, carrying V0.Notification.
## Schema: notification/v0
func on_notifications_new(handler: Callable) -> void:
	on_event("notifications.new", handler)


## `p2p.signal.ack`, carrying V0.P2pSignalAckEvent.
## Schema: p2p-signal-ack-event/v0
func on_p2p_signal_ack(handler: Callable) -> void:
	on_event("p2p.signal.ack", handler)


## `p2p.signal.received`, carrying V0.P2pSignalReceived.
## Schema: p2p-signal-received/v0
func on_p2p_signal_received(handler: Callable) -> void:
	on_event("p2p.signal.received", handler)


## `presence.updated`, carrying V0.Presence.
## Schema: presence/v0
func on_presence_updated(handler: Callable) -> void:
	on_event("presence.updated", handler)


## `session.chat.declared`, carrying V0.SessionChatDeclared.
## Schema: session-chat-declared/v0
func on_session_chat_declared(handler: Callable) -> void:
	on_event("session.chat.declared", handler)


## `session.closed`, carrying V0.SessionClosed.
## Schema: session-closed/v0
func on_session_closed(handler: Callable) -> void:
	on_event("session.closed", handler)


## `session.member.joined`, carrying V0.SessionMemberJoined.
## Schema: session-member-joined/v0
func on_session_member_joined(handler: Callable) -> void:
	on_event("session.member.joined", handler)


## `session.member.left`, carrying V0.SessionMemberLeft.
## Schema: session-member-left/v0
func on_session_member_left(handler: Callable) -> void:
	on_event("session.member.left", handler)


## `session.updated`, carrying V0.SessionUpdated.
## Schema: session-updated/v0
func on_session_updated(handler: Callable) -> void:
	on_event("session.updated", handler)


## Delivers an event frame to its handlers. False for a reply, an unknown type,
## or a type nobody subscribed to -- the host's unhandled-frame path.
func dispatch(frame: Dictionary) -> bool:
	if frame.has("success"):
		return false
	var handlers: Array = _handlers.get(String(frame.get("type", "")), [])
	if handlers.is_empty():
		return false
	for handler: Callable in handlers.duplicate():
		handler.call(frame.get("payload"), frame)
	return true
