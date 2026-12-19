extends AudioStreamPlayer

func _ready() -> void:
	MusicPlayer.stop()

	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true

	play()
