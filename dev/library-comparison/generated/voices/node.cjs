// node.cjs match BODIES CASES OUT: npm robots-parser.  node.cjs url URLS OUT: id TAB base64(url) -> WHATWG href, origin, as JSON.
const fs = require("fs");
const [mode, ...f] = process.argv.slice(2);
const rows = (file) => fs.readFileSync(file, "utf8").split("\n").filter((l) => l.length).map((l) => l.split("\t"));
const bytes = (b) => Buffer.from(b, "base64");
const out = [];
if (mode === "url") {
  for (const [k, u] of rows(f[0])) {
    let got = null;
    try { const x = new URL(bytes(u).toString("utf8")); got = { href: x.href, origin: x.origin, protocol: x.protocol, path: x.pathname, search: x.search }; } catch (e) { if (!(e instanceof TypeError)) throw e; }
    out.push(k + "\t" + JSON.stringify(got));
  }
  fs.writeFileSync(f[1], out.join("\n") + "\n");
} else {
  const parser = require("robots-parser");
  const bodies = new Map(rows(f[0]).map(([k, b]) => [k, bytes(b).toString("utf8")]));
  const seen = new Map();
  for (const [k, b, u, token] of rows(f[1])) {
    let answer;
    try {
      const url = bytes(u).toString("utf8");
      const origin = new URL(url).origin;
      const key = b + "\t" + origin;
      if (!seen.has(key)) { if (seen.size > 50) seen.clear(); seen.set(key, parser(origin + "/robots.txt", bodies.get(b))); }
      const r = seen.get(key).isAllowed(url, token);
      answer = r === true ? "1" : r === false ? "0" : "E:value " + String(r);
    } catch (e) { answer = "E:" + e.name; }
    out.push(k + "\t" + answer);
  }
  fs.writeFileSync(f[2], out.join("\n") + "\n");
}
