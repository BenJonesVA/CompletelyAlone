extends Node

signal message(text: String)

func send(text: String) -> void:
	message.emit(text)
