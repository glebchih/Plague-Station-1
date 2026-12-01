extends Node
## LAN-подбор: UDP-объявления + ENet. Токен исключает само-эхо,
## сравнение токенов исключает гонку «оба стали клиентами».

signal match_found(port: int)
signal matchmaking_failed

const DISCOVERY_PORT := 8911
const MATCH_PORT := 8912
const MAGIC := "plague_station_v1"
const WAIT_TIMEOUT := 3.0

var _udp: PacketPeerUDP
var _ping := 0.0
var _total := 0.0
var _searching := false
var _token := ""
var solo_mode := false
var solo_role := "hunter" # "hunter" или "survivor"

func start_solo(role: String = "hunter") -> void:
	print("[SOLO] start_solo вызвана, роль: ", role)
	solo_mode = true
	solo_role = role
	stop()
	set_process(false)
	get_tree().change_scene_to_file("res://scenes/match.tscn")

func start_matchmaking() -> void:
	_token = str(randi())
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	if _udp.bind(DISCOVERY_PORT) != OK:
		_udp.bind(0)
	_ping = 0.0
	_total = 0.0
	_searching = true

func stop() -> void:
	_searching = false
	if _udp:
		_udp.close()

func _process(delta: float) -> void:
	if not _searching:
		return
	_ping += delta
	_total += delta
	while _udp.get_available_packet_count() > 0:
		var text := _udp.get_packet().get_string_from_utf8()
		if text.begins_with(MAGIC):
			var their := text.substr(MAGIC.length() + 1)
			if their == _token:
				continue # своё эхо
			var ip := _udp.get_packet_ip()
			if _token < their:
				_finish_as_host()
			else:
				_finish_as_client(ip)
			return
	if _ping >= 0.5:
		_ping = 0.0
		_udp.set_dest_address("255.255.255.255", DISCOVERY_PORT)
		_udp.put_packet((MAGIC + "|" + _token).to_utf8_buffer())
	if _total >= WAIT_TIMEOUT:
		_finish_as_host()

func _finish_as_host() -> void:
	_searching = false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(MATCH_PORT, 8) != OK:
		matchmaking_failed.emit()
		return
	multiplayer.multiplayer_peer = peer
	GameState.is_host = true
	match_found.emit(MATCH_PORT)
	_udp.close()

func _finish_as_client(ip: String) -> void:
	_searching = false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip, MATCH_PORT) != OK:
		matchmaking_failed.emit()
		return
	multiplayer.multiplayer_peer = peer
	GameState.is_host = false
	match_found.emit(MATCH_PORT)
	_udp.close()
