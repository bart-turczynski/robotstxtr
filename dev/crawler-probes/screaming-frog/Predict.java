// Predictions for cases.py from crawler-commons, the open Java parser that Nutch and StormCrawler use
// (robotstxtr#37). Fetch crawler-commons 1.6 and slf4j-api 1.7.36 from Maven Central, then:
//   python3 cases.py hex googlebot | java -cp 'jars/*' Predict.java googlebot >> commons.tsv
// "commons" matches names exactly, its default since 1.4; "commons-prefix" is its older way.
import crawlercommons.robots.SimpleRobotRulesParser;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Locale;

public class Predict {
    /** One case per line: id, token, port, targets and the rule file in hexadecimal, tab-separated. */
    public static void main(String[] args) throws Exception {
        for (String row : new String(System.in.readAllBytes(), StandardCharsets.UTF_8).split("\n")) {
            String[] f = row.split("\t");
            byte[] body = java.util.HexFormat.of().parseHex(f[4]);
            String base = "http://127.0.0.1:" + f[2];
            for (boolean exact : new boolean[] {true, false}) {
                var parser = new SimpleRobotRulesParser();
                parser.setExactUserAgentMatching(exact);
                var rules = parser.parseContent(base + "/robots.txt", body, "text/plain",
                    List.of(f[1].toLowerCase(Locale.ROOT)));
                for (String t : f[3].split(" ")) {
                    System.out.println(String.join("\t", args[0], f[0], t, exact ? "commons" : "commons-prefix",
                        rules.isAllowed(base + t) ? "allow" : "disallow", "NA"));
                }
            }
        }
    }
}
