"""Serve cases.py on 127.0.0.1, one port per case, and log every request.

    python3 server.py frog log.jsonl            # rule files written for Screaming Frog's own name
    python3 server.py googlebot log.jsonl

The log is the evidence: one JSON line per request, written before the answer is sent. It listens on
127.0.0.1 only and needs nothing but the standard library. Stop it with Ctrl-C or SIGTERM.
"""

import json
import select
import signal
import socket
import socketserver
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler

from cases import HOST, TARGET_PORT, table


def page(links=()):
    """A small page. Only the homepage has links: to the case's own test pages."""
    items = "".join(f'<a href="{x}">{x}</a> ' for x in links)
    return f"<!doctype html><html><head><title>Test page</title></head><body><h1>Test page</h1>{items}</body></html>".encode()


class Server(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True
    daemon_threads = True
    request_queue_size = 64

    def handle_error(self, request, client_address):
        """A client that hangs up early is a result, not a fault; show anything else."""
        if not isinstance(sys.exc_info()[1], ConnectionError):
            super().handle_error(request, client_address)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version, sys_version = "test-server", ""

    def log_message(self, *args):
        pass

    def answer(self, status, body=b"", kind="text/plain; charset=utf-8", location=None):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        if location:
            self.send_header("Location", location)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def robots(self, case, step):
        """Step 0 is /robots.txt, step n the n-th file of a redirect chain."""
        plan, body = case["plan"], case["robots"].encode()
        if plan.get("cut"):
            self.close_connection = True
        elif "loop" in plan:
            self.answer(301, location="/hop-1.txt" if step == 0 else "/robots.txt")
        elif "hops" in plan:
            if step < plan["hops"]:
                self.answer(301, location=f"/hop-{step + 1}.txt")
            else:
                self.answer(200, body)
        elif "to" in plan:
            name = HOST if plan["to"] == "port" else "localhost"
            self.answer(301, location=f"http://{name}:{TARGET_PORT}/robots.txt")
        else:
            if plan.get("delay") and self.left_within(plan["delay"]):
                return
            self.answer(plan.get("status", 200), body)

    def left_within(self, seconds):
        """Wait before answering; if the client hangs up first, log after how long and say so."""
        start = time.time()
        while time.time() - start < seconds:
            if select.select([self.connection], [], [], 0.25)[0] and not self.connection.recv(1, socket.MSG_PEEK):
                self.server.note(self, client_left_after=round(time.time() - start, 1))
                self.close_connection = True
                return True
        return False

    def do_GET(self):
        case, path = self.server.case, self.path
        self.server.note(self)
        if path == "/robots.txt":
            self.robots(case, 0)
        elif path.startswith("/hop-") and path.endswith(".txt"):
            self.robots(case, int(path[5:-4]))
        else:
            self.answer(200, page(case["targets"] if path == "/" else ()), "text/html; charset=utf-8")

    do_HEAD = do_GET


def main(agent, log_path):
    log, lock = open(log_path, "a", encoding="utf-8"), threading.Lock()

    def note(h, **more):
        row = {
            "t": round(time.time(), 3),
            "case": h.server.case["id"],
            "port": h.server.server_address[1],
            "host": h.headers.get("Host"),
            "method": h.command,
            "path": h.path,
            "agent": h.headers.get("User-Agent"),
            **more,
        }
        with lock:
            log.write(json.dumps(row) + "\n")
            log.flush()

    # The redirect target answers with the same rules as every other fetch case.
    rows = table(agent)
    target = next(c for c in rows if c["id"] == "f200")
    rows.append({**target, "id": "redirect-target", "port": TARGET_PORT})
    servers = []
    for case in rows:
        s = Server((HOST, case["port"]), Handler)
        s.case, s.note = case, note
        servers.append(s)
        threading.Thread(target=s.serve_forever, daemon=True).start()
    print(f"READY {len(servers)} ports from {rows[0]['port']}, agent {agent}", flush=True)
    stop = threading.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: stop.set())
    stop.wait()


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
