"""Serve build/web on the local network so an iPad on the same Wi-Fi can open it.

Usage (from the project folder):
    flutter build web --release --no-web-resources-cdn
    python tool/serve_web.py            # port 8080
    python tool/serve_web.py 9000       # another port
"""
import functools
import http.server
import socket
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "build" / "web"
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8080


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".js": "text/javascript",
        ".mjs": "text/javascript",
        ".json": "application/json",
    }

    def end_headers(self):
        # Always revalidate, so a rebuild shows up on the iPad after a reload.
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def lan_ips():
    ips = set()
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))  # no packet is sent; picks the LAN interface
        ips.add(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    try:
        for info in socket.getaddrinfo(socket.gethostname(), None, socket.AF_INET):
            ips.add(info[4][0])
    except OSError:
        pass
    return sorted(ip for ip in ips if not ip.startswith("127."))


def main():
    if not (ROOT / "index.html").exists():
        sys.exit(f"{ROOT} not found - run: flutter build web --release --no-web-resources-cdn")
    handler = functools.partial(Handler, directory=str(ROOT))
    server = http.server.ThreadingHTTPServer(("0.0.0.0", PORT), handler)
    print("MyDraw is being served. On the iPad (same Wi-Fi) open in Safari:")
    for ip in lan_ips():
        print(f"    http://{ip}:{PORT}")
    print("Press Ctrl+C to stop.", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
