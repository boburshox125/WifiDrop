#!/usr/bin/env python3
"""
WiFiDrop — kompyuter va iPhone o'rtasida Wi-Fi orqali fayl, rasm va matn almashish.

Ishga tushirish:  python wifidrop.py
Faqat Python 3.8+ standart kutubxonasi kerak (qo'shimcha o'rnatish shart emas).
"""
import argparse
import json
import mimetypes
import os
import random
import secrets
import socket
import sys
import threading
import time
import urllib.parse
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

APP_NAME = "WiFiDrop"
VERSION = "1.0.0"
CHUNK = 1024 * 256


def resource_dir() -> Path:
    base = getattr(sys, "_MEIPASS", None)
    return Path(base) / "web" if base else Path(__file__).resolve().parent / "web"


def local_ip() -> str:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def safe_name(name: str) -> str:
    name = os.path.basename(name.replace("\\", "/")).strip()
    name = "".join(c for c in name if c not in '<>:"|?*\x00' and ord(c) >= 32)
    return name.lstrip(".") or f"fayl_{int(time.time())}"


def unique_path(folder: Path, name: str) -> Path:
    p = folder / name
    stem, suf, i = p.stem, p.suffix, 1
    while p.exists():
        p = folder / f"{stem} ({i}){suf}"
        i += 1
    return p


class State:
    def __init__(self, folder: Path, pin: str):
        self.folder = folder
        self.pin = pin
        self.texts = []  # [{id, text, from, time}]
        self.version = 0
        self.lock = threading.Lock()

    def bump(self):
        with self.lock:
            self.version += 1

    def files(self):
        out = []
        for p in self.folder.iterdir():
            if p.is_file() and not p.name.startswith(".") and not p.name.endswith(".part"):
                st = p.stat()
                out.append({
                    "name": p.name,
                    "size": st.st_size,
                    "mtime": st.st_mtime,
                    "type": mimetypes.guess_type(p.name)[0] or "application/octet-stream",
                })
        out.sort(key=lambda f: f["mtime"], reverse=True)
        return out


STATE: State = None  # type: ignore


class Handler(BaseHTTPRequestHandler):
    server_version = f"{APP_NAME}/{VERSION}"

    def log_message(self, fmt, *args):
        sys.stdout.write("  · %s  %s\n" % (self.client_address[0], fmt % args))

    # ---------- helpers ----------
    def is_local(self):
        return self.client_address[0] in ("127.0.0.1", "::1")

    def query(self):
        return urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)

    def authed(self):
        if self.is_local():
            return True
        pin = self.headers.get("X-Pin") or (self.query().get("pin") or [""])[0]
        return secrets.compare_digest(pin, STATE.pin)

    def send_json(self, obj, code=200):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def deny(self):
        self.send_json({"error": "PIN noto'g'ri"}, 401)

    def read_json(self):
        n = int(self.headers.get("Content-Length") or 0)
        if n > 1_000_000:
            return {}
        try:
            return json.loads(self.rfile.read(n) or b"{}")
        except ValueError:
            return {}

    def serve_static(self, rel):
        root = resource_dir()
        p = (root / rel).resolve()
        if root.resolve() not in p.parents and p != root.resolve() or not p.is_file():
            self.send_error(404)
            return
        data = p.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", (mimetypes.guess_type(p.name)[0] or "text/plain") + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    # ---------- routes ----------
    def do_GET(self):
        path = urllib.parse.urlsplit(self.path).path
        if path in ("/", "/index.html"):
            return self.serve_static("index.html")
        if path in ("/manifest.json", "/icon.svg", "/qrcode.js"):
            return self.serve_static(path[1:])
        if path == "/api/info":
            info = {"name": APP_NAME, "version": VERSION, "host": socket.gethostname(),
                    "local": self.is_local()}
            if self.is_local():
                info.update({"url": f"http://{local_ip()}:{self.server.server_address[1]}",
                             "pin": STATE.pin, "folder": str(STATE.folder)})
            return self.send_json(info)
        if not self.authed():
            return self.deny()
        if path == "/api/state":
            return self.send_json({"version": STATE.version, "files": STATE.files(),
                                   "texts": STATE.texts[-50:]})
        if path.startswith("/api/file/"):
            name = safe_name(urllib.parse.unquote(path[len("/api/file/"):]))
            p = STATE.folder / name
            if not p.is_file():
                return self.send_error(404)
            size = p.stat().st_size
            inline = "inline" in self.query()
            self.send_response(200)
            self.send_header("Content-Type", mimetypes.guess_type(name)[0] or "application/octet-stream")
            self.send_header("Content-Length", str(size))
            disp = "inline" if inline else "attachment"
            self.send_header("Content-Disposition",
                             f"{disp}; filename*=UTF-8''{urllib.parse.quote(name)}")
            self.end_headers()
            with open(p, "rb") as f:
                while chunk := f.read(CHUNK):
                    try:
                        self.wfile.write(chunk)
                    except (BrokenPipeError, ConnectionResetError):
                        return
            return
        self.send_error(404)

    def do_POST(self):
        path = urllib.parse.urlsplit(self.path).path
        if path == "/api/auth":
            ok = secrets.compare_digest(str(self.read_json().get("pin", "")), STATE.pin)
            return self.send_json({"ok": ok}, 200 if ok else 401)
        if not self.authed():
            return self.deny()
        if path == "/api/upload":
            name = safe_name((self.query().get("name") or ["fayl"])[0])
            length = int(self.headers.get("Content-Length") or 0)
            dest = unique_path(STATE.folder, name)
            tmp = dest.with_name(dest.name + ".part")
            remaining = length
            try:
                with open(tmp, "wb") as f:
                    while remaining > 0:
                        chunk = self.rfile.read(min(CHUNK, remaining))
                        if not chunk:
                            break
                        f.write(chunk)
                        remaining -= len(chunk)
                if remaining:
                    raise IOError("yuklash uzildi")
                tmp.rename(dest)
            except Exception as e:  # noqa: BLE001
                tmp.unlink(missing_ok=True)
                return self.send_json({"error": str(e)}, 500)
            STATE.bump()
            print(f"  ✔ Qabul qilindi: {dest.name} ({length/1048576:.2f} MB)")
            return self.send_json({"ok": True, "name": dest.name})
        if path == "/api/text":
            text = str(self.read_json().get("text", ""))[:100_000]
            if text.strip():
                STATE.texts.append({"id": secrets.token_hex(4), "text": text,
                                    "from": "Kompyuter" if self.is_local() else "Telefon",
                                    "time": time.time()})
                STATE.texts[:] = STATE.texts[-200:]
                STATE.bump()
            return self.send_json({"ok": True})
        self.send_error(404)

    def do_DELETE(self):
        if not self.authed():
            return self.deny()
        path = urllib.parse.urlsplit(self.path).path
        if path.startswith("/api/file/"):
            p = STATE.folder / safe_name(urllib.parse.unquote(path[len("/api/file/"):]))
            if p.is_file():
                p.unlink()
                STATE.bump()
            return self.send_json({"ok": True})
        if path == "/api/texts":
            STATE.texts.clear()
            STATE.bump()
            return self.send_json({"ok": True})
        self.send_error(404)


def watch_folder():
    last = None
    while True:
        snap = sorted((p.name, p.stat().st_mtime) for p in STATE.folder.iterdir() if p.is_file())
        if last is not None and snap != last:
            STATE.bump()
        last = snap
        time.sleep(1.5)


def main():
    ap = argparse.ArgumentParser(description="WiFiDrop server")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--folder", default=str(Path.home() / "WiFiDrop"))
    ap.add_argument("--pin", default=None, help="4 xonali PIN (standart: tasodifiy)")
    ap.add_argument("--no-browser", action="store_true")
    args = ap.parse_args()

    folder = Path(args.folder).expanduser()
    folder.mkdir(parents=True, exist_ok=True)
    global STATE
    STATE = State(folder, args.pin or f"{random.SystemRandom().randint(0, 9999):04d}")

    server = ThreadingHTTPServer(("0.0.0.0", args.port), Handler)
    threading.Thread(target=watch_folder, daemon=True).start()
    url = f"http://{local_ip()}:{args.port}"
    print(f"""
  ╭──────────────────────────────────────────╮
     {APP_NAME} {VERSION} ishga tushdi
     iPhone'da oching :  {url}
     PIN kod          :  {STATE.pin}
     Papka            :  {folder}
  ╰──────────────────────────────────────────╯
  Kompyuter paneli: http://localhost:{args.port}
  To'xtatish: Ctrl+C
""")
    if not args.no_browser:
        threading.Timer(0.8, lambda: webbrowser.open(f"http://localhost:{args.port}")).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n  Xayr!")


if __name__ == "__main__":
    main()
