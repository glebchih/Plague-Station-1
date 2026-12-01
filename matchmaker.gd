extends Node
## Matchmaker — подбор игры по локальной сети МЕЖДУ РАЗНЫМИ КОМПЬЮТЕРАМИ.
## Полностью заменяет прежний autoload/matchmaker.gd (API совместим почти 1:1,
## но если в меню зовутся другие имена — см. блок «Алиасы» в конце файла).
##
## КАК РАБОТАЕТ:
##  1. На обоих ПК нажимают «Начать игру» (Matchmaker.start_search()).
##  2. Каждые 0.5 с каждый экземпляр шлёт UDP-широковещательный анонс
##     на 255.255.255.255 — его видят все устройства в одной Wi-Fi/LAN-сети.
##  3. Кто первым поймал ЧУЖОЙ анонс — становится клиентом и подключается
##     ENet-протоколом напрямую к IP из анонса.
##  4. Если за 3 секунды чужих анонсов не было — этот ПК сам становится
##     хостом (сервером ENet) и ПРОДОЛЖАЕТ анонсировать себя, чтобы
##     запустившиеся позже могли подключиться.
##  5. Гонка «оба стали хостами одновременно» разрешается сама: у второго
##     порт занят, он продолжает поиск и подключается к первому как клиент.
##
## API для меню:
##   Matchmaker.start_search()         — начать поиск (или стать хостом)
##   Matchmaker.stop()                 — отменить поиск / покинуть лобби
##   Matchmaker.join_direct(ip)        — подключиться вручную по IP (запасной путь)
##   Matchmaker.is_host()              — true, если этот экземпляр стал хостом
##   Matchmaker.host_ip_hint() -> String — локальный IP этого ПК (для подсказки в меню)
## Сигналы:
##   match_found(is_host: bool)        — можно грузить сцену матча
##   join_failed(reason: String)       — не удалось подключиться/создать сервер

signal match_found(is_host: bool)
signal join_failed(reason: String)

const UDP_PORT := 47001          # порт анонсов (UDP, broadcast)
const GAME_PORT := 47000         # порт самой игры (ENet/TCP)
const ANNOUNCE_INTERVAL := 0.5
const HOST_WAIT := 3.0           # тишина, после которой становимся хостом
const MAX_PLAYERS := 4
const MAGIC := "PLAGUE_STATION_V2"

var session_token := ""
var searching := false
var decided := false
var _host_role := false

var _udp: PacketPeerUDP
var _announce_t := 0.0
var _silence_t := 0.0

func _ready() -> void:
	session_token = "%d_%d" % [randi(), Time.get_ticks_msec()]
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

# ---------- ПУБЛИЧНЫЙ API ----------

func start_search() -> void:
	stop()
	searching = true
	decided = false
	_host_role = false
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	var err := _udp.bind(UDP_PORT)
	if err != OK:
		push_warning("Matchmaker: UDP bind failed, код %d" % err)
	_announce_t = 0.0
	_silence_t = 0.0
	set_process(true)

func stop() -> void:
	searching = false
	decided = false
	_host_role = false
	if _udp != null:
		_udp.close()
		_udp = null
	set_process(false)

## Ручное подключение: используется, если broadcast в сети заблокирован
## (например, включена изоляция клиентов на роутере).
## IP хоста можно узнать на его ПК командой ipconfig (строка «IPv4-адрес»).
func join_direct(ip: String) -> void:
	if ip.is_empty():
		join_failed.emit("Пустой IP-адрес")
		return
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, GAME_PORT)
	if err != OK:
		join_failed.emit("Не удалось создать клиент: код %d" % err)
		return
	multiplayer.multiplayer_peer = peer
	match_found.emit(false)

func is_host() -> bool:
	return _host_role

## Локальный IPv4 этого ПК — можно показать в меню «ваш IP» для ручного входа.
func host_ip_hint() -> String:
	for addr in IP.get_local_addresses():
		var s := str(addr)
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			return s
	return "127.0.0.1"

# ---------- ЦИКЛ ПОИСКА ----------

func _process(_delta: float) -> void:
	if _udp == null:
		return
	_poll_udp()
	# Хост после старта матча продолжает анонсировать себя — поздние игроки смогут зайти.
	_announce_t -= _delta
	if _announce_t <= 0.0 and (searching or _host_role):
		_announce_t = ANNOUNCE_INTERVAL
		_send_announce()
	if _host_role or decided or not searching:
		return
	_silence_t += _delta
	if _silence_t >= HOST_WAIT:
		_become_host()

func _poll_udp() -> void:
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet()
		var txt := pkt.get_string_from_utf8()
		if not txt.begins_with(MAGIC):
			continue
		var parts := txt.split("|")
		# Свой собственный анонс (эхо) отфильтровываем по токену сессии.
		if parts.size() < 3 or parts[1] == session_token:
			continue
		if decided or _host_role or not searching:
			# Мы уже хост/клиент — чужой анонс игнорируем.
			continue
		_connect_client(parts[2])
		return

func _send_announce() -> void:
	if _udp == null:
		return
	_udp.set_dest_address("255.255.255.255", UDP_PORT)
	_udp.put_packet(("%s|%s|" % [MAGIC, session_token]).to_utf8_buffer())

func _connect_client(ip: String) -> void:
	decided = true
	searching = false
	_host_role = false
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, GAME_PORT)
	if err != OK:
		# Не вышло — продолжаем искать, станем хостом по таймеру тишины.
		decided = false
		searching = true
		join_failed.emit("Не удалось подключиться к %s (код %d)" % [ip, err])
		return
	multiplayer.multiplayer_peer = peer
	match_found.emit(false)

func _become_host() -> void:
	decided = true
	searching = false
	_host_role = true
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, MAX_PLAYERS)
	if err != OK:
		# Порт занят — на другом ПК хост создался первым. Продолжаем поиск:
		# в течение 0.5 с поймаем его анонс и подключимся клиентом.
		decided = false
		_host_role = false
		searching = true
		_silence_t = HOST_WAIT  # не ждать ещё 3 с — сразу ловить анонс
		return
	multiplayer.multiplayer_peer = peer
	match_found.emit(true)

# ---------- АЛИАСЫ (совместимость с меню) ----------

func find_match() -> void:
	start_search()

func cancel() -> void:
	stop()

func leave() -> void:
	stop()
	multiplayer.multiplayer_peer = null
