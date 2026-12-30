// LIB BODIES CASES OUT, LIB one of texting_robots, robotstxt, robotxt.
use base64::{engine::general_purpose::STANDARD, Engine};
use std::{collections::HashMap, fs, io::Write, panic};

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mut bodies: HashMap<String, Vec<u8>> = HashMap::new();
    for l in fs::read_to_string(&a[2]).unwrap().lines() {
        let (k, b) = l.split_once('\t').unwrap();
        bodies.insert(k.into(), STANDARD.decode(b).unwrap());
    }
    panic::set_hook(Box::new(|_| {}));
    let mut out = std::io::BufWriter::new(fs::File::create(&a[4]).unwrap());
    let mut key = (String::new(), String::new());
    let mut texting: Option<texting_robots::Robot> = None;
    let mut xt: Option<robotxt::Robots> = None;
    for l in fs::read_to_string(&a[3]).unwrap().lines() {
        let f: Vec<&str> = l.split('\t').collect();
        let body = &bodies[f[1]];
        let raw = STANDARD.decode(f[2]).unwrap();
        let fresh = key != (f[1].to_string(), f[3].to_string());
        if fresh {
            key = (f[1].to_string(), f[3].to_string());
            texting = None;
            xt = None;
        }
        let answer = panic::catch_unwind(panic::AssertUnwindSafe(|| -> Result<bool, String> {
            let url = String::from_utf8(raw).map_err(|_| "E:url not UTF-8".to_string())?;
            match a[1].as_str() {
                "texting_robots" => {
                    if texting.is_none() {
                        texting = Some(texting_robots::Robot::new(f[3], body).map_err(|_| "E:parse".to_string())?);
                    }
                    Ok(texting.as_ref().unwrap().allowed(&url))
                }
                "robotstxt" => {
                    let text = std::str::from_utf8(body).map_err(|_| "E:body not UTF-8".to_string())?;
                    Ok(robotstxt::DefaultMatcher::default().one_agent_allowed_by_robots(text, f[3], &url))
                }
                "robotxt" => {
                    if xt.is_none() {
                        xt = Some(robotxt::Robots::parse(body, f[3]));
                    }
                    Ok(xt.as_ref().unwrap().is_allowed(target(&url)))
                }
                _ => std::process::exit(2),
            }
        }));
        let text = match answer {
            Ok(Ok(true)) => "1".to_string(),
            Ok(Ok(false)) => "0".to_string(),
            Ok(Err(e)) => e,
            Err(_) => "E:panic".to_string(),
        };
        writeln!(out, "{}\t{}", f[0], text).unwrap();
    }
    out.flush().unwrap();
}

fn target(url: &str) -> &str {
    let rest = url.find("://").map(|i| &url[i + 3..]).unwrap_or(url);
    rest.find('/').map(|i| &rest[i..]).unwrap_or("/")
}
