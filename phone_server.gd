extends Node

signal player_connected(player_id: int)
signal player_disconnected(player_id: int)
# Утаснаас ирсэн сонголтын мессеж ("ready"). Selection scene сонсоно.
signal selection_message(player_id: int, msg: Dictionary)

const HTTP_PORT := 8080
const WS_PORT := 8081
const TIMEOUT_MS := 2000

# Утасны дэлгэцийн горим (Godot шийднэ): "lobby", "selection", "battle"
const SELECTION_MESSAGES: Array[String] = ["ready"]
const SLOT_ORDER: Array[String] = ["style", "skill1", "skill2", "skill3", "mobility"]

var _http := TCPServer.new()
var _server := TCPServer.new()

var _http_clients: Array = []
var _peers: Dictionary = {}
var _controllers: Dictionary = {}

var _html: String
var _next_peer_id: int = 0

var _mode: String = "battle"
var _skill_lists: Dictionary = {}        # {player_id: Array} battle товчнууд
var _selection_states: Dictionary = {}   # {player_id: Dictionary} сүүлд илгээсэн selection төлөв


func _ready() -> void:
	_html = FileAccess.get_file_as_string(
		"res://controller.html"
	)

	var http_error := _http.listen(
		HTTP_PORT, "0.0.0.0"
	)
	var ws_error := _server.listen(
		WS_PORT, "0.0.0.0"
	)

	if http_error != OK or ws_error != OK:
		push_error("PhoneServer start failed")
		_http.stop()
		_server.stop()
		return

	for address in IP.get_local_addresses():
		if address.begins_with("192.168.") \
		or address.begins_with("10.") \
		or address.begins_with("172."):
			print(
				"Phone Controller: http://%s:%d"
				% [address, HTTP_PORT]
			)


func register_controller(
	player_id: int,
	controller: NetworkController
) -> void:
	_controllers[player_id] = controller
	controller.connected = is_player_connected(player_id)


func is_player_connected(player_id: int) -> bool:
	for data in _peers.values():
		if data["player"] == player_id:
			return true

	return false


func _process(_delta: float) -> void:
	_process_http()
	_process_websocket()


# ---------------- HTTP ----------------

func _process_http() -> void:
	while _http.is_connection_available():
		_http_clients.append({
			"tcp": _http.take_connection(),
			"request": "",
			"time": Time.get_ticks_msec()
		})

	for data in _http_clients.duplicate():
		var tcp: StreamPeerTCP = data["tcp"]
		tcp.poll()

		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED \
		or Time.get_ticks_msec() - data["time"] > 3000:
			tcp.disconnect_from_host()
			_http_clients.erase(data)
			continue

		var count := tcp.get_available_bytes()

		if count > 0:
			data["request"] += tcp.get_utf8_string(count)

		if data["request"].length() > 8192:
			tcp.disconnect_from_host()
			_http_clients.erase(data)
			continue

		if not "\r\n\r\n" in data["request"]:
			continue

		var body := _html.to_utf8_buffer()

		var header := (
			"HTTP/1.1 200 OK\r\n"
			+ "Content-Type: text/html; charset=utf-8\r\n"
			+ "Content-Length: %d\r\n" % body.size()
			+ "Connection: close\r\n\r\n"
		)

		tcp.put_data(header.to_utf8_buffer())
		tcp.put_data(body)
		tcp.disconnect_from_host()

		_http_clients.erase(data)


# ---------------- WebSocket ----------------

func _process_websocket() -> void:
	while _server.is_connection_available():
		var tcp := _server.take_connection()
		var socket := WebSocketPeer.new()

		if socket.accept_stream(tcp) != OK:
			continue

		_next_peer_id += 1

		_peers[_next_peer_id] = {
			"socket": socket,
			"player": 0,
			"last_seen": Time.get_ticks_msec()
		}

	for peer_id in _peers.keys():
		var data: Dictionary = _peers[peer_id]
		var socket: WebSocketPeer = data["socket"]

		socket.poll()

		if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			while socket.get_available_packet_count() > 0:
				var packet := socket.get_packet()

				if packet.size() > 1024:
					continue

				var msg = JSON.parse_string(
					packet.get_string_from_utf8()
				)

				if msg is Dictionary:
					_handle_message(peer_id, msg)

		if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_remove_peer(peer_id)
			continue

		if Time.get_ticks_msec() - data["last_seen"] > TIMEOUT_MS:
			socket.close(-1)
			_remove_peer(peer_id)


func _handle_message(
	peer_id: int,
	msg: Dictionary
) -> void:
	var data: Dictionary = _peers[peer_id]

	data["last_seen"] = Time.get_ticks_msec()

	if msg.get("t") == "join":
		_join_player(peer_id, int(msg.get("id", 0)))
		return

	var player_id: int = data["player"]

	if player_id == 0:
		return

	# Сонголтын мессеж: тулааны controller руу биш, Selection scene рүү
	if str(msg.get("t", "")) in SELECTION_MESSAGES:
		selection_message.emit(player_id, msg)
		return

	var controller = _controllers.get(player_id)

	if is_instance_valid(controller):
		controller.handle(msg)


func _join_player(peer_id: int, player_id: int) -> void:
	var data: Dictionary = _peers[peer_id]
	var socket: WebSocketPeer = data["socket"]

	if data["player"] != 0:
		return

	if player_id not in [1, 2] \
	or is_player_connected(player_id):
		socket.send_text(JSON.stringify({
			"t": "error",
			"message": "Player unavailable"
		}))
		return

	data["player"] = player_id

	var controller = _controllers.get(player_id)

	if is_instance_valid(controller):
		controller.connected = true

	socket.send_text(JSON.stringify({
		"t": "joined",
		"id": player_id
	}))

	# Дахин холбогдсон утсанд одоогийн горим, сонголтын төлөвийг сэргээнэ
	_send_state(player_id)

	player_connected.emit(player_id)


func _remove_peer(peer_id: int) -> void:
	var player_id: int = _peers[peer_id]["player"]

	_peers.erase(peer_id)

	if player_id == 0:
		return

	var controller = _controllers.get(player_id)

	if is_instance_valid(controller):
		controller.connected = false
		controller.release_all()

	player_disconnected.emit(player_id)


func get_local_ip() -> String:
	for address in IP.get_local_addresses():

		if address.begins_with("192.168."):
			return address

		if address.begins_with("10."):
			return address

		var parts := address.split(".")

		if parts.size() == 4 and parts[0] == "172":
			var second := int(parts[1])

			if second >= 16 and second <= 31:
				return address

	return ""


func get_controller_url(player_id: int) -> String:
	var ip := get_local_ip()

	if ip.is_empty():
		return ""

	return "http://%s:%d/?player=%d" % [
		ip,
		HTTP_PORT,
		player_id
	]


func is_running() -> bool:
	return _http.is_listening() and _server.is_listening()


# ---------------- Горим, сонголт ----------------

func get_mode() -> String:
	return _mode


# Утасны дэлгэцийг солино: "lobby", "selection", "battle". Холболт дахин үүсэхгүй.
func set_mode(new_mode: String) -> void:
	_mode = new_mode
	if new_mode != "selection":
		_selection_states.clear()
	for player_id in [1, 2]:
		if is_player_connected(player_id):
			_send_state(player_id)


func clear_selection_states() -> void:
	_selection_states.clear()


# state: {"t": "selection", "loadout": {slot: id}, "locked": bool, "rules": {...}}
func send_selection_state(player_id: int, state: Dictionary) -> void:
	_selection_states[player_id] = state
	send_to_player(player_id, state)


func send_to_player(player_id: int, message: Dictionary) -> void:
	for data in _peers.values():
		var socket: WebSocketPeer = data["socket"]
		if data["player"] == player_id \
		and socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify(message))


func _send_state(player_id: int) -> void:
	send_to_player(player_id, {"t": "mode", "m": _mode})

	if _mode == "battle" and _skill_lists.has(player_id):
		send_to_player(player_id, {"t": "loadout", "skills": _skill_lists[player_id]})

	if _mode == "selection":
		send_to_player(player_id, {"t": "catalog", "skills": SkillCatalog.phone_catalog()})
		if _selection_states.has(player_id):
			send_to_player(player_id, _selection_states[player_id])


# ---------------- Тулааны товчнууд ----------------

# loadout: {"style": "res://...tscn", "skill1": "res://...tscn", ...}
func send_loadout(player_id: int, loadout: Dictionary) -> void:
	var list: Array = []
	for slot in SLOT_ORDER:
		if loadout.has(slot):
			list.append(_describe_skill(slot, str(loadout[slot])))
	_skill_lists[player_id] = list
	send_to_player(player_id, {"t": "loadout", "skills": list})


func _describe_skill(slot: String, path: String) -> Dictionary:
	var entry := SkillCatalog.entry_by_path(path)
	var element: String = entry.get("element", "")
	return {
		"slot": slot,
		"name": SkillCatalog.name_of(path),
		"color": SkillCatalog.color_of(element),
		"aim": slot != "style",
	}
