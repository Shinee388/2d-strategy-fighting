extends Control

signal start_pressed
signal settings_pressed

@onready var play_button: Button =$CenterContainer/HBoxContainer/VBoxContainer/Button2
@onready var settings_button: Button =$CenterContainer/HBoxContainer/VBoxContainer/Button3
@onready var exit_button: Button =$CenterContainer/HBoxContainer/VBoxContainer/Button4

@onready var qr1 = $CenterContainer/HBoxContainer/player1/QRCodeRect
@onready var qr2 = $CenterContainer/HBoxContainer/player2/QRCodeRect

@onready var status1: Label = $CenterContainer/HBoxContainer/player1/Status
@onready var status2: Label = $CenterContainer/HBoxContainer/player2/Status


func _ready() -> void:
	play_button.pressed.connect(start_pressed.emit)
	settings_button.pressed.connect(settings_pressed.emit)
	exit_button.pressed.connect(get_tree().quit)

	PhoneServer.player_connected.connect(
		_on_connection_changed
	)

	PhoneServer.player_disconnected.connect(
		_on_connection_changed
	)

	setup_qr()
	update_status()


func setup_qr() -> void:
	if not PhoneServer.is_running():
		qr1.hide()
		qr2.hide()
		return

	var url1 := PhoneServer.get_controller_url(1)
	var url2 := PhoneServer.get_controller_url(2)

	if url1.is_empty() or url2.is_empty():
		qr1.hide()
		qr2.hide()
		return

	qr1.data = url1.to_utf8_buffer()
	qr2.data = url2.to_utf8_buffer()

	qr1.update()
	qr2.update()

	print("P1 QR: ", url1)
	print("P2 QR: ", url2)


func _on_connection_changed(_player_id: int) -> void:
	update_status()


func update_status() -> void:
	set_status(status1, 1)
	set_status(status2, 2)


func set_status(label: Label, id: int) -> void:
	if not PhoneServer.is_running():
		label.text = "Server error"
		label.modulate = Color.RED

	elif PhoneServer.get_local_ip().is_empty():
		label.text = "No LAN IP"
		label.modulate = Color.ORANGE

	elif PhoneServer.is_player_connected(id):
		label.text = "Connected"
		label.modulate = Color.GREEN

	else:
		label.text = "Keyboard / Waiting"
		label.modulate = Color.WHITE
