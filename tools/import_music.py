"""Acquire only curated CC0 tracks. Report each download and decode outcome separately."""
import hashlib, json, pathlib, subprocess, tempfile, urllib.parse
from concurrent.futures import ThreadPoolExecutor

tracks=json.loads(pathlib.Path("docs/MUSIC_SOURCES.json").read_text())
dest=pathlib.Path("assets/audio/music")
dest.mkdir(parents=True,exist_ok=True)
def acquire(item):
    filename=item["filename"]
    urls=[f"https://{host}/sites/default/files/{urllib.parse.quote(filename)}" for host in ("lpc.opengameart.org","opengameart.org")]
    attempts=[]
    for url in urls:
        with tempfile.TemporaryDirectory() as tmp:
            p=pathlib.Path(tmp)/filename
            try:
                result=subprocess.run(["curl","-fL","--max-time","25","--silent","--show-error",url,"-o",str(p)],capture_output=True,timeout=30)
                if result.returncode:
                    attempts.append({"url":url,"error":result.stderr.decode(errors="replace")[-200:]})
                    continue
                probe=subprocess.run(["ffprobe","-v","error","-select_streams","a:0","-show_entries","stream=codec_name,duration","-of","json",str(p)],capture_output=True,timeout=20,check=True)
                stream=json.loads(probe.stdout)["streams"][0]
                duration=float(stream["duration"])
                if stream["codec_name"]!="mp3" or duration<5:
                    raise ValueError("unexpected codec or short duration")
                data=p.read_bytes()
                if len(data)>30_000_000: raise ValueError("track exceeds size limit")
                target=dest/(item["id"]+".mp3")
                target.write_bytes(data)
                return {**item,"status":"downloaded_needs_listening_review","path":str(target),"url":url,"duration_seconds":round(duration,2),"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest(),"attempts":attempts}
            except (subprocess.SubprocessError,ValueError,KeyError,IndexError,OSError) as exc:
                attempts.append({"url":url,"error":str(exc)[:200]})
    return {**item,"status":"unavailable","attempts":attempts}
with ThreadPoolExecutor(max_workers=5) as pool:
    records=list(pool.map(acquire, tracks))
pathlib.Path("docs/MUSIC_IMPORT.json").write_text(json.dumps(records,indent=2,ensure_ascii=False))
print(json.dumps([{k:r[k] for k in ("id","status")} for r in records],indent=2))
# Update inventory after successful additions; preserve all other asset files.
inventory=[]
for p in sorted(pathlib.Path("assets").rglob("*")):
    if p.is_file() and p.name!="inventory.json":
        inventory.append({"path":str(p),"bytes":p.stat().st_size,"sha256":hashlib.sha256(p.read_bytes()).hexdigest()})
pathlib.Path("assets/inventory.json").write_text(json.dumps(inventory,indent=2))
