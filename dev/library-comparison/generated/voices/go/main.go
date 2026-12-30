// LIB BODIES CASES OUT, LIB one of temoto, grobotstxt.
package main

import (
	"bufio"
	"encoding/base64"
	"fmt"
	"net/url"
	"os"
	"strings"

	"github.com/jimsmart/grobotstxt"
	"github.com/temoto/robotstxt"
)

func rows(file string, each func([]string)) {
	in, err := os.Open(file)
	if err != nil {
		panic(err)
	}
	sc := bufio.NewScanner(in)
	sc.Buffer(make([]byte, 1<<20), 1<<26)
	for sc.Scan() {
		each(strings.Split(sc.Text(), "\t"))
	}
	if sc.Err() != nil {
		panic(sc.Err())
	}
}

func text(s string) string {
	b, err := base64.StdEncoding.DecodeString(s)
	if err != nil {
		panic(err)
	}
	return string(b)
}

func main() {
	lib := os.Args[1]
	bodies := map[string]string{}
	rows(os.Args[2], func(f []string) { bodies[f[0]] = text(f[1]) })
	file, err := os.Create(os.Args[4])
	if err != nil {
		panic(err)
	}
	w := bufio.NewWriter(file)
	last := ""
	var data *robotstxt.RobotsData
	var bad error
	rows(os.Args[3], func(f []string) {
		body, ok := bodies[f[1]]
		if !ok {
			panic("no body " + f[1])
		}
		raw, answer := text(f[2]), ""
		func() {
			defer func() {
				if r := recover(); r != nil {
					answer = "E:panic"
				}
			}()
			yes := false
			if lib == "temoto" {
				if f[1] != last {
					last = f[1]
					data, bad = robotstxt.FromBytes([]byte(body))
				}
				if bad != nil {
					answer = "E:parse"
					return
				}
				u, err := url.Parse(raw)
				if err != nil {
					answer = "E:url"
					return
				}
				path := u.EscapedPath()
				if u.RawQuery != "" || u.ForceQuery {
					path += "?" + u.RawQuery
				}
				yes = data.TestAgent(path, f[3])
			} else {
				yes = grobotstxt.AgentAllowed(body, f[3], raw)
			}
			if yes {
				answer = "1"
			} else {
				answer = "0"
			}
		}()
		fmt.Fprintf(w, "%s\t%s\n", f[0], answer)
	})
	if w.Flush() != nil || file.Close() != nil {
		panic("write")
	}
}
