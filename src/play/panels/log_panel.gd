extends RichTextLabel
## Protokoll: alles, was die App gemeldet hat, in ganzen Sätzen.


func _init(shell: Node) -> void:
	bbcode_enabled = false
	scroll_following = true
	selection_enabled = true
	custom_minimum_size.y = 60
	add_theme_font_size_override("normal_font_size", Look.FONT_SMALL)
	for message: String in shell.messages:
		_add(message)
	shell.message_logged.connect(_add)


func _add(message: String) -> void:
	var now := Time.get_time_dict_from_system()
	add_text("%02d:%02d  %s\n" % [now["hour"], now["minute"], message])
