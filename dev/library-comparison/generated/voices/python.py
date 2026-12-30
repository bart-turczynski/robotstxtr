"""python.py stdlib|protego|robotspy BODIES CASES OUT. A refusal or an odd answer is written as E:..., never as an answer."""
import base64
import sys

lib, bodies_file, cases_file, out_file = sys.argv[1:]
if lib == "stdlib":
    import urllib.robotparser

    def read(body):
        p = urllib.robotparser.RobotFileParser()
        p.parse(body.decode("utf-8", "surrogateescape").splitlines())
        return lambda url, token: p.can_fetch(token, url)
elif lib == "protego":
    from protego import Protego

    def read(body):
        p = Protego.parse(body.decode("utf-8", "surrogateescape"))
        return lambda url, token: p.can_fetch(url, token)
elif lib == "robotspy":
    import robots

    def read(body):
        p = robots.RobotsParser.from_string(body.decode("utf-8", "surrogateescape"))
        return lambda url, token: p.can_fetch(token, url)
else:
    sys.exit("no such library")

bodies = {}
for line in open(bodies_file, encoding="ascii"):
    k, b = line.rstrip("\n").split("\t")
    bodies[k] = base64.b64decode(b, validate=True)
last = ask = None
with open(cases_file, encoding="ascii") as cases, open(out_file, "w", encoding="utf-8") as out:
    for line in cases:
        k, b, url, token = line.rstrip("\n").split("\t")
        try:
            if b != last:
                last, ask = b, None
                ask = read(bodies[b])
            if ask is None:
                raise ValueError("body refused")
            got = ask(base64.b64decode(url).decode("utf-8", "surrogateescape"), token)
            answer = "1" if got is True else "0" if got is False else f"E:value {got!r}"
        except Exception as e:
            answer = "E:" + type(e).__name__
        out.write(f"{k}\t{answer}\n")
