"""SHA-256 checksums and a VirusTotal check for a finished build (tools/export_release.sh, step 6).

    python tools/release_check.py builds/windows                         look the exe and dll up by hash (nothing uploaded)
    python tools/release_check.py builds/windows --upload                upload the ones VirusTotal hasn't seen, wait, report
    python tools/release_check.py builds/windows --sums out.txt --zip Z  also write the checksums (zip, exe, dll, pack)

An upload can't be taken back: VirusTotal shares files with antivirus companies and its paying customers. Only the
exe and the dll are ever sent, never the pack or the zip (over the 650 MB limit anyway).
The key is the user's VIRUSTOTAL_API_KEY environment variable, never in the repo or printed.
Exit code: 0 nothing flagged, 1 something flagged, 2 no full answer (no key, no connection, not scanned yet).
"""
import argparse
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid

API = "https://www.virustotal.com/api/v3"
WAIT_S = 900  # how long one upload's analysis may take
POLL_S = 20  # (the free key allows 4 requests a minute)


def api_key():
    key = os.environ.get("VIRUSTOTAL_API_KEY", "")
    if not key and sys.platform == "win32":  # set after this shell started: read the saved one
        import winreg
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as k:
                key = winreg.QueryValueEx(k, "VIRUSTOTAL_API_KEY")[0]
        except OSError:
            pass
    return key.strip()


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 22), b""):
            h.update(block)
    return h.hexdigest()


def call(url, key, data=None, ctype=None):
    """The JSON answer, or None for 404 (never seen). Waits and retries when over the free key's rate."""
    for attempt in range(4):
        req = urllib.request.Request(url, data=data, headers={"x-apikey": key, "accept": "application/json"})
        if ctype:
            req.add_header("content-type", ctype)
        try:
            with urllib.request.urlopen(req, timeout=600) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if e.code == 429 and attempt < 3:
                time.sleep(61)
                continue
            raise


def upload(path, key):
    """Sends the file and waits for its analysis. False if it isn't finished in time."""
    url = call(API + "/files/upload_url", key)["data"]  # (the plain endpoint stops at 32 MB)
    edge = uuid.uuid4().hex
    with open(path, "rb") as f:
        body = (f'--{edge}\r\nContent-Disposition: form-data; name="file"; filename="{os.path.basename(path)}"\r\n'
                "Content-Type: application/octet-stream\r\n\r\n").encode() + f.read() + f"\r\n--{edge}--\r\n".encode()
    aid = call(url, key, body, f"multipart/form-data; boundary={edge}")["data"]["id"]
    end = time.time() + WAIT_S
    while time.time() < end:
        time.sleep(POLL_S)
        a = call(f"{API}/analyses/{aid}", key)
        if a and a["data"]["attributes"]["status"] == "completed":
            return True
    return False


def check(path, digest, key, may_upload):
    """Prints one file's result. 0 clean, 1 flagged, 2 no answer."""
    name = os.path.basename(path)
    link = f"https://www.virustotal.com/gui/file/{digest}"
    seen = call(f"{API}/files/{digest}", key)
    if seen is None or not seen["data"]["attributes"].get("last_analysis_results"):
        if not may_upload:
            print(f"  --  {name}: VirusTotal has no scan of this file (--upload sends it)")
            return 2
        print(f"  ..  {name}: uploading, then waiting for the scan (a few minutes)", flush=True)
        if not upload(path, key):
            print(f"  --  {name}: still scanning after {WAIT_S // 60} min, look later: {link}")
            return 2
        seen = call(f"{API}/files/{digest}", key)
        if seen is None:
            print(f"  --  {name}: scanned, but the report isn't up yet: {link}")
            return 2
    results = seen["data"]["attributes"]["last_analysis_results"]
    bad = {v: r for v, r in results.items() if r["category"] in ("malicious", "suspicious")}
    gave = sum(r["category"] in ("malicious", "suspicious", "harmless", "undetected") for r in results.values())
    if not gave:
        print(f"  --  {name}: no antivirus gave a verdict: {link}")
        return 2
    print(f"  {'!!' if bad else 'ok'}  {name}: {len(bad)}/{gave} flagged  {link}")
    for v, r in sorted(bad.items()):
        print(f"        {v}: {r.get('result') or r['category']}")
    return 1 if bad else 0


def main():
    p = argparse.ArgumentParser()
    p.add_argument("folder")
    p.add_argument("--zip", action="append", default=[], help="a zip for --sums; can be given twice")
    p.add_argument("--sums", help="write the checksums to this file")
    p.add_argument("--upload", action="store_true", help="send files VirusTotal hasn't seen (can't be undone)")
    a = p.parse_args()
    files = [os.path.join(a.folder, n) for n in sorted(os.listdir(a.folder)) if n.lower().endswith((".exe", ".dll"))]
    if not files:
        print(f"  --  no exe or dll in {a.folder}")
        return 2
    sums = {f: sha256(f) for f in files}
    if a.sums:
        rest = [os.path.join(a.folder, n) for n in sorted(os.listdir(a.folder)) if n.lower().endswith(".pck")]
        listed = a.zip + files + rest
        with open(a.sums, "w", encoding="ascii", newline="\n") as out:
            for f in listed:
                out.write(f"{sums.get(f) or sha256(f)}  {os.path.basename(f)}\n")  # (sha256sum's own format)
        print(f"  ok  checksums: {a.sums}")
    key = api_key()
    if not key:
        print("  --  VirusTotal skipped: VIRUSTOTAL_API_KEY is not set")
        return 2
    codes = []
    for f in files:
        try:
            codes.append(check(f, sums[f], key, a.upload))
        except (OSError, KeyError, ValueError) as e:  # (URLError and HTTPError are OSErrors)
            print(f"  --  {os.path.basename(f)}: VirusTotal didn't answer ({type(e).__name__}: {e})")
            codes.append(2)
    return 1 if 1 in codes else max(codes)


if __name__ == "__main__":
    sys.exit(main())
