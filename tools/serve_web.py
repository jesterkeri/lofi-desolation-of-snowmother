"""Local server for the web build (build/web) that tells the browser never to cache.

Python's plain http.server sends no caching rules, so after a rebuild the browser could keep running the old
index.pck. Every response here carries Cache-Control: no-store, so a reload always loads the latest export.

Usage: python tools/serve_web.py [port] [directory] [MB a second for each file, to see what a slow connection sees]
"""
import functools
import http.server
import sys
import time

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 4341
ROOT = sys.argv[2] if len(sys.argv) > 2 else "build/web"
PACE = float(sys.argv[3]) * 1e6 if len(sys.argv) > 3 else 0


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".wasm": "application/wasm"}

    def end_headers(self):
        if self.path.split("?")[0].endswith(".br"):  # the engine, squeezed beforehand (tools/squeeze_wasm.mjs)
            self.send_header("Content-Encoding", "br")
        self.send_header("Cache-Control", "no-store, must-revalidate")
        self.send_header("Expires", "0")
        super().end_headers()

    def copyfile(self, source, outputfile):
        if not PACE:
            return super().copyfile(source, outputfile)
        while part := source.read(65536):
            outputfile.write(part)
            time.sleep(len(part) / PACE)


class Server(http.server.ThreadingHTTPServer):
    request_queue_size = 64  # (Python's own is 5: two browsers starting at once lost files, one of them the music's script)


if __name__ == "__main__":
    handler = functools.partial(NoCacheHandler, directory=ROOT)
    with Server(("127.0.0.1", PORT), handler) as httpd:
        print(f"serving {ROOT} on http://127.0.0.1:{PORT} (no caching)")
        httpd.serve_forever()
