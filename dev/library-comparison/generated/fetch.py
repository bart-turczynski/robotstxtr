"""fetch.py BODIES PORTS_FILE: one origin (port of 127.0.0.1) for each status, redirect chain and body. Writes port TAB kind TAB body id."""
import base64
import http.server
import sys
import threading

bodies = [l.rstrip("\n").split("\t") for l in open(sys.argv[1], encoding="utf-8")]
KINDS = ["200"] * 10 + ["201", "203", "204", "206", "400", "401", "403", "404", "405", "410", "418", "429", "451", "500", "501", "502", "503", "504", "599"]
KINDS += [f"hops{n}" for n in (1, 2, 4, 5, 6, 7, 10, 11)] + ["loop", "nolocation", "hops1-404", "hops1-500", "304", "hops5-503"]


def handler(kind, body):
    class H(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def do_GET(self):
            where, status, more = self.path, kind, {}
            if kind.startswith("hops"):
                n, _, end = kind[4:].partition("-")
                at = 0 if where == "/robots.txt" else int(where.rsplit("/", 1)[1])
                status = end or "200"
                if at < int(n):
                    status, more = ["301", "302", "307", "308"][at % 4], {"Location": f"/hop/{at + 1}"}
            elif kind == "loop":
                status, more = "302", {"Location": "/robots.txt"}
            elif kind == "nolocation":
                status = "301"
            data = b"" if status in ("204", "304") else body
            self.send_response(int(status), "x")
            self.send_header("Content-Type", "text/plain")
            for k, v in more.items():
                self.send_header(k, v)
            if status not in ("204", "304"):
                self.send_header("Content-Length", str(len(data)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *a):
            pass
    return H


rows = []
for i, kind in enumerate(KINDS):
    name, data = bodies[i % len(bodies)]
    s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler(kind, base64.b64decode(data)))
    threading.Thread(target=s.serve_forever, daemon=True).start()
    rows.append(f"{s.server_address[1]}\t{kind}\t{name}\n")
with open(sys.argv[2] + ".new", "w") as f:
    f.writelines(rows)
import os
os.rename(sys.argv[2] + ".new", sys.argv[2])
threading.Event().wait()
