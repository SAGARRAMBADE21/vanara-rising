"""Talks to the running Unreal editor over its own agent connection (this computer only).
python unreal/call.py tools                      names of the tools
python unreal/call.py <tool> '<json arguments>'  runs one tool"""
import json
import sys
import urllib.request

URL = "http://localhost:8000/mcp"
session = None


def send(method, params=None, number=None, wait=600):
    global session
    body = {"jsonrpc": "2.0", "method": method, "params": params or {}}
    if number is not None:
        body["id"] = number
    head = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream"}
    if session:
        head["Mcp-Session-Id"] = session
    with urllib.request.urlopen(urllib.request.Request(URL, json.dumps(body).encode(), head), timeout=wait) as r:
        session = r.headers.get("Mcp-Session-Id") or session
        text = r.read().decode("utf8")
    if number is None or not text.strip():
        return None
    for line in ([l[5:] for l in text.splitlines() if l.startswith("data:")] or [text]):
        d = json.loads(line)
        if d.get("id") == number:
            if "error" in d:
                raise SystemExit("error: " + json.dumps(d["error"])[:3000])
            return d["result"]


hello = send("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "vanara-build", "version": "1"}}, 1, 30)
send("notifications/initialized")
if sys.argv[1] == "tools":
    print(hello.get("serverInfo"))
    for t in send("tools/list", {}, 2)["tools"]:
        print("-", t["name"], "|", t.get("description", "")[:200].replace("\n", " "), "|", json.dumps(t.get("inputSchema", {}).get("properties", {}))[:400])
else:
    result = send("tools/call", {"name": sys.argv[1], "arguments": json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}}, 2)
    for part in result.get("content", []):
        print(part.get("text", f"[{part.get('type')}]")[:12000])
    sys.exit(1 if result.get("isError") else 0)
