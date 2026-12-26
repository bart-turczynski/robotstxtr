"""One headless Screaming Frog crawl of the test server (macOS, licensed app).

    python3 run.py OUT frog rules                 # every page of the rules cases, as a list
    python3 run.py OUT googlebot rules
    python3 run.py OUT frog fetch
    python3 run.py OUT frog fetch --only f503     # the pages of the named cases
    python3 run.py OUT frog fetch --start f503    # follow links from that case's homepage instead

OUT gets server.jsonl (the evidence), app.log and the app's exports. The app writes the license
holder's details to its output, so those lines never reach app.log. It works in the user's own settings
folder and signs in to the user's connected accounts at every start: ask the owner first, and compare the
folder before and after. With a login for PageSpeed Insights saved in the app, version 25.1 submits the
pages it crawled to that service although config.py leaves it off; see design/screaming-frog-probes.md,
"If you repeat this". Disconnect it in the app first. The app also saves every crawl in the user's list of crawls.

The launcher starts a separate Java process that outlived it once, so a stop goes to their whole process
group. That stop was written after the session of 2026-12-25 and has only been tried on a stand-in.
"""

import argparse
import os
import pathlib
import re
import signal
import subprocess
import sys
import threading
import time

from cases import table

HERE = pathlib.Path(__file__).resolve().parent
APP = "/Applications/Screaming Frog SEO Spider.app/Contents/MacOS/ScreamingFrogSEOSpiderLauncher"
TABS = "Internal:All,Response Codes:All,Response Codes:Blocked by Robots.txt,Response Codes:No Response"
REPORTS = "Crawl Overview,Issues Overview:Found in Crawl"
PRIVATE = re.compile(r"licen[cs]e|credential|user ?name|cookie|e-?mail|account|token", re.I)
MAX_KB = 2_500_000


def rss_kb(pid):
    """Memory of a process and its children, in KB."""
    rows = [tuple(map(int, r.split())) for r in
            subprocess.run(["ps", "-axo", "pid=,ppid=,rss="], capture_output=True, text=True).stdout.splitlines()]
    family, size = {pid}, -1
    while len(family) != size:
        size = len(family)
        family |= {p for p, parent, _ in rows if parent in family}
    return sum(r for p, _, r in rows if p in family)


def copy_safe(stream, path):
    with open(path, "w", encoding="utf-8") as f:
        for line in stream:
            f.write("[line withheld]\n" if PRIVATE.search(line) else line)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("out")
    p.add_argument("agent")
    p.add_argument("set")
    p.add_argument("--only", default="")
    p.add_argument("--start")
    p.add_argument("--retries", action="store_true", help="keep the app's default retries after a 5xx")
    p.add_argument("--limit", type=int, default=300)
    a = p.parse_args()
    out = pathlib.Path(a.out).resolve()
    out.mkdir(parents=True)
    only = set(filter(None, a.only.split(",")))
    rows = [c for c in table(a.agent) if c["set"] == a.set and (not only or c["id"] in only)]
    pages = [f"http://127.0.0.1:{c['port']}{t}" for c in rows for t in c["targets"]]
    (out / "list.txt").write_text("\n".join(pages) + "\n")
    make = [sys.executable, HERE / "config.py", a.agent, *(["retries"] if a.retries else [])]
    config = subprocess.run(make, capture_output=True, text=True, check=True)
    (out / "config.json").write_text(config.stdout)
    what = ["--crawl-list", str(out / "list.txt")]
    if a.start:
        what = ["--crawl", f"http://127.0.0.1:{next(c['port'] for c in rows if c['id'] == a.start)}/"]
    command = [APP, "--headless", *what, "--output-folder", str(out), "--overwrite", "--export-format", "csv",
               "--export-tabs", TABS, "--save-report", REPORTS, "--config", str(out / "config.json")]
    server = subprocess.Popen([sys.executable, HERE / "server.py", a.agent, out / "server.jsonl"],
                              stdout=subprocess.PIPE, text=True)
    try:
        ready = server.stdout.readline().strip()
        assert ready.startswith("READY"), "the server did not start"
        start, peak, why = time.time(), 0, "finished"
        app = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, errors="replace", cwd=out,
                               start_new_session=True)
        reader = threading.Thread(target=copy_safe, args=(app.stdout, out / "app.log"))
        reader.start()
        while app.poll() is None:
            peak = max(peak, rss_kb(app.pid))
            if peak > MAX_KB or time.time() - start > a.limit:
                why = "stopped: memory" if peak > MAX_KB else "stopped: time"
                os.killpg(app.pid, signal.SIGTERM)
                app.wait(60)
            time.sleep(1)
        reader.join()
        print(f"{ready}; {len(pages)} pages; {why}, exit {app.returncode}, "
              f"{time.time() - start:.0f} s, peak {peak // 1024} MB")
    finally:
        server.terminate()
        server.wait()


if __name__ == "__main__":
    main()
