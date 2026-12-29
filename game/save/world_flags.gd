class_name WorldFlags
extends RefCounted

const VERSION := 1
var _facts: Dictionary = {}

func contains(key: String) -> bool:
    return _facts.has(key)

func record(key: String) -> bool:
    if key.strip_edges().is_empty() or contains(key):
        return false
    _facts[key] = true
    return true

func snapshot() -> Dictionary:
    var keys := _facts.keys()
    keys.sort()
    return {"version": VERSION, "facts": keys}

func restore(value: Variant) -> bool:
    if not value is Dictionary:
        return false
    var version: Variant = value.get("version")
    if typeof(version) not in [TYPE_INT, TYPE_FLOAT] or version != VERSION:
        return false
    var facts: Variant = value.get("facts")
    if not facts is Array:
        return false
    var candidate: Dictionary = {}
    for key in facts:
        if not key is String or key.strip_edges().is_empty() or candidate.has(key):
            return false
        candidate[key] = true
    _facts = candidate
    return true
