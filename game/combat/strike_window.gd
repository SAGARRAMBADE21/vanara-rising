class_name StrikeWindow
extends RefCounted

# One instance per live attack. Query contacts before advancing the tick.
var _tick := 0
var _start := 0
var _end := 0
var _finish := 0
var _seen: Dictionary = {}

func begin(windup: int, active: int, recovery: int) -> bool:
    if running() or windup < 0 or active < 1 or recovery < 0:
        return false
    _tick = 0
    _start = windup
    _end = windup + active
    _finish = _end + recovery
    _seen.clear()
    return true

func running() -> bool:
    return _tick < _finish

func claim(target_id: int) -> bool:
    if _tick < _start or _tick >= _end or _seen.has(target_id):
        return false
    _seen[target_id] = true
    return true

func advance() -> void:
    if running():
        _tick += 1

func cancel() -> void:
    _tick = _finish
    _seen.clear()
