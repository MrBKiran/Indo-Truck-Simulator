"""Downloads the CC0 source photos listed in sources.json and records where each came from.

    python -I tools/assets/fetch_assets.py --out <folder> --plan     list files and the total size, download nothing
    python -I tools/assets/fetch_assets.py --out <folder>            download, verify, write provenance.json

The folder must be outside the game project: the game ships only the smaller textures made from these files.
Standard library only. Every asset goes into its own folder. Files already present and verified are skipped. The script
refuses to start when the total is above "limit_mb" in sources.json.
"""
import argparse
import concurrent.futures as futures
import hashlib
import json
import pathlib
import sys
import time
import urllib.parse
import urllib.request
import zipfile

HEADERS = {"User-Agent": "cc0-asset-fetch/1.0"}
HOSTS = ("polyhaven.com", "polyhaven.org", "ambientcg.com")
HERE = pathlib.Path(__file__).resolve().parent


def host_ok(url):
    parts = urllib.parse.urlparse(url)
    host = parts.hostname or ""
    return parts.scheme == "https" and any(host == h or host.endswith("." + h) for h in HOSTS)


def get(url, timeout=60):
    if not host_ok(url):
        raise ValueError("refusing a file from another site: " + url)
    with urllib.request.urlopen(urllib.request.Request(url, headers=HEADERS), timeout=timeout) as r:
        return r.read()


def get_json(url):
    for attempt in range(3):
        try:
            return json.loads(get(url))
        except Exception:
            if attempt == 2:
                raise
            time.sleep(1.0 + attempt)


def safe_name(name):
    """A plain relative path inside the asset's own folder, or an error."""
    p = pathlib.PurePosixPath(name)
    if p.is_absolute() or ".." in p.parts or ":" in name or "\\" in name:
        raise ValueError("unsafe file name: " + name)
    return str(p)


def list_files(src):
    jobs = []
    for a, maps in src["polyhaven_textures"].items():
        jobs.append(("texture", a, maps))
    for a, res in src["polyhaven_hdris"].items():
        jobs.append(("hdri", a, res))
    for a in src["polyhaven_models"]:
        jobs.append(("model", a, None))
    if src["ambientcg"]:
        jobs.append(("ambientcg", ",".join(src["ambientcg"]), src["ambientcg"]))

    def one(job):
        kind, asset, extra = job
        out = []
        if kind == "ambientcg":
            d = get_json("https://ambientcg.com/api/v2/full_json?id=%s&include=downloadData" % urllib.parse.quote(asset, safe=","))
            for a in d["foundAssets"]:
                want = extra[a["assetId"]]
                for z in a["downloadFolders"]["default"]["downloadFiletypeCategories"]["zip"]["downloads"]:
                    if z["attribute"] == want:
                        out.append({"asset": a["assetId"], "site": "ambientcg.com", "path": safe_name(z["fileName"]), "url": z["fullDownloadPath"],
                                    "size": int(z["size"]), "md5": None})
            return out
        d = get_json("https://api.polyhaven.com/files/" + asset)

        def add(path, f):
            out.append({"asset": asset, "site": "polyhaven.com", "path": safe_name(path), "url": f["url"], "size": int(f["size"]), "md5": f.get("md5")})
        if kind == "texture":
            for m in extra:
                f = d[m]["1k"]["jpg"]
                add(f["url"].rsplit("/", 1)[1], f)
        elif kind == "hdri":
            f = d["hdri"][extra]["hdr"]
            add(f["url"].rsplit("/", 1)[1], f)
        else:
            g = d["gltf"]["1k"]["gltf"]
            add(g["url"].rsplit("/", 1)[1], g)
            for name, f in g["include"].items():
                add(name, f)
        return out

    files = []
    with futures.ThreadPoolExecutor(8) as ex:
        for r in ex.map(one, jobs):
            files.extend(r)
    return files


def digest(path, algo):
    h = hashlib.new(algo)
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def fetch(root, f):
    folder = root / f["site"].split(".")[0] / f["asset"]
    dest = folder / f["path"]
    if not (dest.exists() and dest.stat().st_size == f["size"] and (f["md5"] is None or digest(dest, "md5") == f["md5"])):
        dest.parent.mkdir(parents=True, exist_ok=True)
        data = None
        for attempt in range(3):
            try:
                data = get(f["url"], 180)
                break
            except Exception:
                if attempt == 2:
                    raise
                time.sleep(2.0 + attempt)
        if len(data) != f["size"]:
            raise ValueError("%s: expected %d bytes, got %d" % (dest.name, f["size"], len(data)))
        if f["md5"] and hashlib.md5(data).hexdigest() != f["md5"]:
            raise ValueError("%s: checksum differs from the one the site publishes" % dest.name)
        dest.write_bytes(data)
    if dest.suffix == ".zip":
        with zipfile.ZipFile(dest) as z:
            for info in z.infolist():
                if not info.is_dir():
                    target = folder / safe_name(info.filename)
                    if not target.exists():
                        target.parent.mkdir(parents=True, exist_ok=True)
                        target.write_bytes(z.read(info))
    return {**f, "sha256": digest(dest, "sha256")}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--plan", action="store_true")
    a = ap.parse_args()
    src = json.loads((HERE / "sources.json").read_text(encoding="utf-8"))
    files = list_files(src)
    total = sum(f["size"] for f in files) / 1e6
    by = {}
    for f in files:
        by[f["asset"]] = by.get(f["asset"], 0) + f["size"]
    for k in sorted(by, key=by.get, reverse=True):
        print("%8.1f MB  %s" % (by[k] / 1e6, k))
    print("TOTAL %.1f MB in %d files, limit %d MB" % (total, len(files), src["limit_mb"]))
    if total > src["limit_mb"]:
        print("Above the approved limit: nothing downloaded.")
        return 2
    if a.plan:
        return 0
    root = pathlib.Path(a.out)
    t0 = time.time()
    with futures.ThreadPoolExecutor(8) as ex:
        done = list(ex.map(lambda f: fetch(root, f), files))
    (root / "provenance.json").write_text(json.dumps({
        "licence": "CC0 1.0 (public domain dedication): polyhaven.com/license and ambientcg.com licence pages",
        "fetched_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "files": done}, indent=1), encoding="utf-8")
    print("downloaded and verified %d files in %.0f s" % (len(done), time.time() - t0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
