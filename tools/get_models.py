"""Downloads the approved sculpting tools and models and checks every file against the published SHA-256."""
import hashlib, json, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
H = {"User-Agent": "game-asset-fetcher/1.0"}
ROOT = Path(sys.argv[2]).resolve()   # a folder outside the repo
api = lambda u: json.load(urllib.request.urlopen(urllib.request.Request(u, headers=H), timeout=40))
jobs = []
def hf(repo, folder, names):
    for s in api(f"https://huggingface.co/api/models/{repo}?blobs=true")["siblings"]:
        if s["rfilename"] in names:
            jobs.append((f"https://huggingface.co/{repo}/resolve/main/{s['rfilename']}", ROOT / folder / Path(s["rfilename"]).name, s["size"], s["lfs"]["sha256"]))
def gh(repo, tag, folder, names):
    for a in api(f"https://api.github.com/repos/{repo}/releases/" + (f"tags/{tag}" if tag else "latest"))["assets"]:
        if any(a["name"].endswith(n) for n in names):
            jobs.append((a["browser_download_url"], ROOT / folder / a["name"], a["size"], (a.get("digest") or ":").split(":")[1]))
part = sys.argv[1]
if part == "tools":
    gh("pwilkin/trellis.cpp", "v0.8.1", "zips", ["trellis-cuda12-windows-x64.zip"])
    gh("leejet/stable-diffusion.cpp", None, "zips", ["bin-win-cuda12-x64.zip", "cudart-sd-bin-win-cu12-x64.zip"])
if part == "picture":
    hf("leejet/Z-Image-Turbo-GGUF", "models/zimage", ["z_image_turbo-Q6_K.gguf"])
    hf("unsloth/Qwen3-4B-GGUF", "models/zimage", ["Qwen3-4B-Q4_K_M.gguf"])
    hf("Comfy-Org/z_image_turbo", "models/zimage", ["split_files/vae/ae.safetensors"])
if part == "sculpt":
    hf("ilintar/trellis2-gguf", "models/trellis", [f"q8/{n}.gguf" for n in ("birefnet", "dinov3", "shape_dec", "shape_flow_1024", "shape_flow_512", "ss_dec", "ss_flow", "tex_dec", "tex_flow_1024", "tex_flow_512")] + ["shape_enc.gguf"])
def run(j):
    url, path, size, sha = j
    path.parent.mkdir(parents=True, exist_ok=True)
    for go in range(6):
        have = path.stat().st_size if path.exists() else 0
        if have < size:
            try:
                q = urllib.request.Request(url, headers={**H, "Range": f"bytes={have}-"} if have else H)
                with urllib.request.urlopen(q, timeout=60) as r, open(path, "ab" if have and r.status == 206 else "wb") as f:
                    while b := r.read(1 << 20):
                        f.write(b)
            except Exception as e:
                print("again", path.name, e, flush=True)
                continue
        if path.stat().st_size == size:
            break
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while b := f.read(1 << 22):
            h.update(b)
    ok = path.stat().st_size == size and (not sha or h.hexdigest() == sha)
    print("ok " if ok else "BAD", path.name, round(size / 1e6), "MB", "" if sha else "(no published checksum)", flush=True)
    return ok
print(part, len(jobs), "files", round(sum(j[2] for j in jobs) / 1e9, 2), "GB", flush=True)
with ThreadPoolExecutor(3) as p:
    good = list(p.map(run, jobs))
sys.exit(0 if all(good) and good else 1)
