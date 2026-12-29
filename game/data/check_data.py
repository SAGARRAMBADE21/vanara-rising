"""Check quests.json, dialogue/*.json and codex.json against the outline and the contracts.

    python3 game/data/check_data.py

Prints MISSING for a file or dialogue that is not written yet and FAULT for anything else.
Exit code 1 on either.
"""
import json
from pathlib import Path
import re
import sys

DATA = Path(__file__).resolve().parent
DOCS = DATA.parents[1] / "docs"
SPEAKERS = set("hanuman rama lakshmana sugriva vali tara angada jambavan nala nila swayamprabha "
               "sampati sita rakshasi vikataksha matanga narrator".split())
STEP_KEYS = {"id": str, "text": str, "type": str, "target": str, "count": int, "marker": str, "mood": str,
             "start_dialogue": str, "end_dialogue": str, "flags": list}
FLAG = re.compile(r"ch\d/[a-z][a-z0-9_]*")
STEP_WORDS = 9
LINES = range(3, 10)
LINE_WORDS = 24
CODEX_ENTRIES = range(20, 29)
CODEX_WORDS = range(40, 81)

faults: list[str] = []
missing: list[str] = []


def fault(where: str, what: str) -> None:
    faults.append(f"{where}: {what}")


def words(text: str) -> int:
    return sum(any(c.isalnum() for c in part) for part in re.split(r"[\s\u2013\u2014]+", text))


def load(path: Path):
    """The file's content, or None after reporting why it can't be read."""
    name = path.relative_to(DATA).as_posix()

    def pairs(items):
        seen = {}
        for key, value in items:
            if key in seen:
                fault(name, f"key '{key}' appears twice")
            seen[key] = value
        return seen

    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=pairs)
    except FileNotFoundError:
        missing.append(name)
    except ValueError as error:
        fault(name, f"not valid JSON: {error}")
    return None


def shaped(value, keys: dict, where: str) -> bool:
    """True when value is an object with exactly these keys, each of the right type."""
    if not isinstance(value, dict):
        fault(where, "must be an object")
        return False
    before = len(faults)
    for key in keys.keys() - value.keys():
        fault(where, f"'{key}' is missing")
    for key in value.keys() - keys.keys():
        fault(where, f"'{key}' is not in the format")
    for key in keys.keys() & value.keys():
        if type(value[key]) is not keys[key]:
            fault(where, f"'{key}' must be {keys[key].__name__}")
        elif keys[key] is str and value[key] != value[key].strip():
            fault(where, f"'{key}' has spaces at an end")
    return len(faults) == before


def once(items, where: str, what: str) -> None:
    items = list(items)
    for item in sorted({i for i in items if items.count(i) > 1}):
        fault(where, f"{what} '{item}' appears twice")


def read_docs() -> dict:
    """Chapters, steps, moods, zones and dialogue ids as the outline and the brief name them."""
    outline = (DOCS / "outline.md").read_text(encoding="utf-8")
    brief = (DOCS / "briefs" / "vr-story.md").read_text(encoding="utf-8")
    chapters, zones, rows = [], set(), ""
    for line in outline.split("## Moods")[0].splitlines():
        if head := re.fullmatch(r"### `(\w+)`: (.+)", line.strip()):
            chapters.append({"id": head[1], "title": head[2].strip(), "steps": []})
        elif row := re.match(r"\| `(\w+)` \| (\w+)(?: ×(\d+))? \| `(\w+)` \|", line):
            chapters[-1]["steps"].append((row[1], row[2], row[4], int(row[3] or 1)))
            rows += line
        for names in re.findall(r"[Zz]ones? ((?:`\w+`(?:, )?)+)", line):
            zones.update(re.findall(r"\w+", names))
    moods = set(re.findall(r"`(\w+)`", outline.split("## Moods")[1].split("##")[0]))
    dialogue = set(re.findall(r"`(ch\d_\w+)`", rows + brief))
    return {"chapters": chapters, "zones": zones, "moods": moods, "dialogue": dialogue}


def spoken(step: dict) -> list[str]:
    """The dialogue ids a step uses."""
    talk = step["target"] if step["type"] == "talk" else ""
    return [i for i in (step["start_dialogue"], talk, step["end_dialogue"]) if i]


def check_quests(docs: dict) -> dict[str, list[dict]]:
    """Reports faults in quests.json. Returns the well-formed steps of each chapter."""
    good: dict[str, list[dict]] = {}
    data = load(DATA / "quests.json")
    if data is None or not shaped(data, {"version": int, "chapters": list}, "quests.json"):
        return good
    if data["version"] != 1:
        fault("quests.json", "version must be 1")
    wanted = {c["id"]: c for c in docs["chapters"]}
    chapters = [c for i, c in enumerate(data["chapters"])
                if shaped(c, {"id": str, "title": str, "steps": list}, f"quests.json chapter {i + 1}")]
    if [c["id"] for c in chapters] != list(wanted):
        fault("quests.json", f"chapters must be {', '.join(wanted)}, in this order")
    targets = {step[2] for c in wanted.values() for step in c["steps"]}
    for chapter in chapters:
        name, plan = chapter["id"], wanted.get(chapter["id"])
        steps = [s for i, s in enumerate(chapter["steps"]) if shaped(s, STEP_KEYS, f"{name} step {i + 1}")]
        good[name] = steps
        if plan is None:
            continue
        if chapter["title"] != plan["title"]:
            fault(name, f"title must be '{plan['title']}'")
        if [s["id"] for s in steps] != [p[0] for p in plan["steps"]]:
            fault(name, f"steps must be {', '.join(p[0] for p in plan['steps'])}, in this order")
        by_id = {p[0]: p for p in plan["steps"]}
        for step in steps:
            where = f"{name}/{step['id']}"
            if step["id"] in by_id and (step["type"], step["target"], step["count"]) != by_id[step["id"]][1:]:
                fault(where, "type, target and count must be {} {} {}".format(*by_id[step["id"]][1:]))
            if not 1 <= words(step["text"]) <= STEP_WORDS:
                fault(where, f"text has {words(step['text'])} words, 1 to {STEP_WORDS} allowed")
            if step["mood"] not in docs["moods"]:
                fault(where, f"unknown mood '{step['mood']}'")
            if step["marker"] and step["marker"] not in targets | docs["zones"]:
                fault(where, f"marker '{step['marker']}' is not an id in the outline")
            if not step["flags"]:
                fault(where, "has no flag")
            for flag in step["flags"]:
                if not (isinstance(flag, str) and FLAG.fullmatch(flag) and flag[:3] == name[:3]):
                    fault(where, f"flag {flag!r} must look like {name[:3]}/word")
    every = [s for steps in good.values() for s in steps]
    once((str(f) for s in every for f in s["flags"]), "quests.json", "flag")
    used = [i for s in every for i in spoken(s)]
    once(used, "quests.json", "dialogue")
    for unused in sorted(docs["dialogue"] - set(used)):
        fault("quests.json", f"no step plays dialogue '{unused}'")
    for extra in sorted(set(used) - docs["dialogue"]):
        fault("quests.json", f"dialogue '{extra}' is not in the outline or the brief")
    return good


def check_dialogue(quests: dict[str, list[dict]]) -> None:
    folder = DATA / "dialogue"
    for path in sorted(folder.glob("*")):
        if path.name not in {f"{chapter}.json" for chapter in quests}:
            fault(f"dialogue/{path.name}", "is not named after a chapter")
    for chapter, steps in quests.items():
        name = f"dialogue/{chapter}.json"
        data = load(folder / f"{chapter}.json")
        if data is None:
            continue
        if not isinstance(data, dict):
            fault(name, "must be an object")
            continue
        wanted = {i for s in steps for i in spoken(s)}
        missing.extend(f"{name}: {key}" for key in sorted(wanted - data.keys()))
        for extra in sorted(data.keys() - wanted):
            fault(name, f"no step of this chapter plays '{extra}'")
        for key, lines in data.items():
            if not isinstance(lines, list):
                fault(key, "must be a list of lines")
                continue
            if len(lines) not in LINES:
                fault(key, f"has {len(lines)} lines, {LINES[0]} to {LINES[-1]} allowed")
            texts = []
            for number, line in enumerate(lines, 1):
                where = f"{key} line {number}"
                if not shaped(line, {"speaker": str, "text": str, "mood": str}, where):
                    continue
                if line["speaker"] not in SPEAKERS:
                    fault(where, f"unknown speaker '{line['speaker']}'")
                if not 1 <= words(line["text"]) <= LINE_WORDS:
                    fault(where, f"has {words(line['text'])} words, 1 to {LINE_WORDS} allowed")
                if not re.fullmatch(r"[a-z_]+", line["mood"]):
                    fault(where, f"mood '{line['mood']}' must be one small word")
                texts.append(line["text"])
            once(texts, key, "line")


def check_codex(quests: dict[str, list[dict]]) -> None:
    data = load(DATA / "codex.json")
    if data is None:
        return
    if not isinstance(data, list):
        fault("codex.json", "must be a list")
        return
    if len(data) not in CODEX_ENTRIES:
        fault("codex.json", f"has {len(data)} entries, about 24 expected")
    flags = {str(f) for steps in quests.values() for s in steps for f in s["flags"]}
    entries = [e for i, e in enumerate(data)
               if shaped(e, dict.fromkeys(("id", "title", "text", "unlock"), str), f"codex.json entry {i + 1}")]
    for entry in entries:
        where = f"codex.json '{entry['id']}'"
        if not re.fullmatch(r"[a-z][a-z0-9_]*", entry["id"]):
            fault(where, "id must be small letters, digits and _")
        if not entry["title"]:
            fault(where, "has no title")
        if words(entry["text"]) not in CODEX_WORDS:
            fault(where, f"text has {words(entry['text'])} words, {CODEX_WORDS[0]} to {CODEX_WORDS[-1]} allowed")
        if entry["unlock"] not in flags:
            fault(where, f"unlock '{entry['unlock']}' is not a flag in quests.json")
    for key in ("id", "title", "text"):
        once((e[key] for e in entries), "codex.json", key)


def main() -> int:
    quests = check_quests(read_docs())
    check_dialogue(quests)
    check_codex(quests)
    for line in missing:
        print("MISSING " + line)
    for line in faults:
        print("FAULT " + line)
    print(f"{len(faults)} faults, {len(missing)} missing" if faults or missing else "OK")
    return 1 if faults or missing else 0


if __name__ == "__main__":
    sys.exit(main())
