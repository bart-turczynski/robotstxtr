// BODIES CASES OUT: crawler-commons SimpleRobotRulesParser.
import crawlercommons.robots.BaseRobotRules;
import crawlercommons.robots.SimpleRobotRulesParser;
import java.io.PrintWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;

public class Java {
  public static void main(String[] a) throws Exception {
    Map<String, byte[]> bodies = new HashMap<>();
    for (String l : Files.readAllLines(Path.of(a[0]))) {
      String[] f = l.split("\t", -1);
      bodies.put(f[0], Base64.getDecoder().decode(f[1]));
    }
    SimpleRobotRulesParser p = new SimpleRobotRulesParser();
    String key = null;
    BaseRobotRules r = null;
    try (PrintWriter out = new PrintWriter(Files.newBufferedWriter(Path.of(a[2])))) {
      for (String l : Files.readAllLines(Path.of(a[1]))) {
        String[] f = l.split("\t", -1);
        String answer;
        try {
          String url = new String(Base64.getDecoder().decode(f[2]), StandardCharsets.UTF_8);
          String k = f[1] + "\t" + f[3];
          if (!k.equals(key)) {
            key = null;
            r = p.parseContent("https://example.com/robots.txt", bodies.get(f[1]), "text/plain", List.of(f[3].toLowerCase(Locale.ROOT)));
            key = k;
          }
          answer = r.isAllowed(url) ? "1" : "0";
        } catch (Exception e) {
          answer = "E:" + e.getClass().getSimpleName();
        }
        out.println(f[0] + "\t" + answer);
      }
      if (out.checkError()) throw new Exception("write");
    }
  }
}
