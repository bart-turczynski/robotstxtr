// Google's own parser and matcher, unchanged (google/robotstxt 22b355ff).
//   google match BODIES CASES OUT       id TAB allowed TAB matching_line TAB ever_seen_specific_agent
//   google parse BODIES OUT             id TAB line TAB type TAB hex(name) TAB hex(value), one row per callback
// BODIES: id TAB base64. CASES: id TAB body id TAB base64(url) TAB token.
#include <cstdio>
#include <fstream>
#include <iostream>
#include <string>
#include <unordered_map>
#include <vector>

#include "absl/strings/escaping.h"
#include "robots.h"

static std::vector<std::string> split(const std::string& s) {
  std::vector<std::string> f;
  size_t a = 0, b;
  while ((b = s.find('\t', a)) != std::string::npos) { f.push_back(s.substr(a, b - a)); a = b + 1; }
  f.push_back(s.substr(a));
  return f;
}
static std::string decode(const std::string& s) {
  std::string out;
  if (!absl::Base64Unescape(s, &out)) { std::cerr << "bad base64\n"; std::exit(3); }
  return out;
}
struct Rows : googlebot::RobotsParseHandler {
  std::ofstream* out; std::string id;
  void row(int line, const char* type, absl::string_view name, absl::string_view value) {
    *out << id << '\t' << line << '\t' << type << '\t' << absl::BytesToHexString(name) << '\t'
         << absl::BytesToHexString(value) << '\n';
  }
  void HandleRobotsStart() override {}
  void HandleRobotsEnd() override { *out << id << "\t0\tend\t\t\n"; }
  void HandleUserAgent(int l, absl::string_view v) override { row(l, "user-agent", "", v); }
  void HandleAllow(int l, absl::string_view v) override { row(l, "allow", "", v); }
  void HandleDisallow(int l, absl::string_view v) override { row(l, "disallow", "", v); }
  void HandleSitemap(int l, absl::string_view v) override { row(l, "sitemap", "", v); }
  void HandleUnknownAction(int l, absl::string_view a, absl::string_view v) override { row(l, "unknown", a, v); }
};
int main(int argc, char** argv) {
  const std::string mode = argc > 1 ? argv[1] : "";
  if (!((mode == "match" && argc == 5) || (mode == "parse" && argc == 4))) return 2;
  std::unordered_map<std::string, std::string> bodies;
  std::ifstream in(argv[2]);
  std::ofstream out(argv[argc - 1], std::ios::binary);
  std::string line;
  while (std::getline(in, line)) {
    auto f = split(line);
    if (f.size() != 2) return 3;
    if (mode == "parse") {
      Rows rows; rows.out = &out; rows.id = f[0];
      const std::string body = decode(f[1]);
      googlebot::ParseRobotsTxt(body, &rows);
    } else {
      bodies[f[0]] = decode(f[1]);
    }
  }
  if (mode == "match") {
    std::ifstream cases(argv[3]);
    while (std::getline(cases, line)) {
      auto f = split(line);
      if (f.size() != 4) return 3;
      googlebot::RobotsMatcher m;
      const bool ok = m.OneAgentAllowedByRobots(bodies.at(f[1]), f[3], decode(f[2]));
      out << f[0] << '\t' << (ok ? 1 : 0) << '\t' << m.matching_line() << '\t' << (m.ever_seen_specific_agent() ? 1 : 0) << '\n';
    }
  }
  out.flush();
  return out ? 0 : 4;
}
