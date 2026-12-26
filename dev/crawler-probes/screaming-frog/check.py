"""Test the server without any crawler: python3 check.py [agent]

It starts the server, asks every robots.txt and page with http.client, and compares status, bytes and
redirects with the table. f-slow90 is only checked for silence in the first second.
"""

import http.client
import pathlib
import subprocess
import sys
import tempfile
import urllib.parse

from cases import HOST, SIZE_RULES, table


def get(port, path, timeout=20):
    c = http.client.HTTPConnection(HOST, port, timeout=timeout)
    try:
        c.request("GET", path, headers={"User-Agent": "check"})
        r = c.getresponse()
        return r.status, r.getheader("Location"), r.read()
    except (http.client.RemoteDisconnected, TimeoutError) as e:
        return type(e).__name__, None, b""
    finally:
        c.close()


def walk(port, limit=30):
    """Follow redirects by hand; return the answers met."""
    path, met = "/robots.txt", []
    while len(met) < limit:
        status, to, body = get(port, path, 1 if port == SLOW else 20)
        met.append((status, to, body))
        if status != 301 or not to:
            break
        parts = urllib.parse.urlsplit(to)
        port, path = parts.port or port, parts.path
    return met


agent = sys.argv[1] if len(sys.argv) > 1 else "frog"
rows = table(agent)
SLOW = next(c["port"] for c in rows if c["id"] == "f-slow90")
bad = 0
with tempfile.TemporaryDirectory() as tmp:
    server = subprocess.Popen(
        [sys.executable, str(pathlib.Path(__file__).with_name("server.py")), agent, f"{tmp}/log"],
        stdout=subprocess.PIPE, text=True,
    )
    try:
        print(server.stdout.readline().strip())
        for c in rows:
            plan, met = c["plan"], walk(c["port"])
            status, _, body = met[-1]
            hops = plan.get("hops", 1 if "to" in plan else 0)
            want = {"cut": "RemoteDisconnected", "loop": 301}.get(next(iter(plan), ""), plan.get("status", 200))
            want = "TimeoutError" if c["port"] == SLOW else want
            ok = status == want and (len(met) - 1 == hops or "loop" in plan)
            ok = ok and (want in ("RemoteDisconnected", "TimeoutError", 301) or body == c["robots"].encode())
            ok = ok and all(get(c["port"], t)[0] == 200 for t in c["targets"])
            bad += not ok
            if not ok:
                print("WRONG", c["id"], status, len(met) - 1, len(body))
    finally:
        server.terminate()
        server.wait()
big = next(c for c in rows if c["id"] == "f-big")["robots"].encode()
for path, offset in SIZE_RULES.items():
    line = f"Disallow: {path}\n".encode()
    if big[offset:offset + len(line)] != line or big[offset - 1:offset] != b"\n":
        bad += 1
        print("WRONG offset", path)
print(f"{len(rows)} cases, {bad} wrong; big body {len(big)} bytes")
sys.exit(bool(bad))
