extends Node
## Stands in for `Save` while save_service.gd is still the placeholder.

class Flags extends WorldFlags:
	var events: Node

	func record(key: String) -> bool:
		var fresh := super(key)
		if fresh:
			events.flag_recorded.emit(key)
		return fresh

var flags := Flags.new()
