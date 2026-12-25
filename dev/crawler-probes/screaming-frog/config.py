"""Write a Screaming Frog 25.1 configuration that holds only what this study sets.

    python3 config.py googlebot > googlebot.json
    python3 config.py googlebot retries     # leave the retries after a 5xx at the app's default

The key names come from the app's own saved format, which is not documented. Version 25.1 accepted so
small a file on 2026-12-25. For the keys left out it took its own defaults, not the user's saved ones.
"""

import json
import sys

from cases import AGENTS

token, _, _, header = AGENTS[sys.argv[1]]
settings = (
    {
        "userAgentConfig": {"userAgent": header, "robotsUserAgent": token},
        "crawlConfig": {
            "robotsTxtMode": "RESPECT",
            "showInternalBlockedByRobots": True,
            "showExternalBlockedByRobots": True,
            "limitCrawlTotal": True,
            "crawlTotalLimit": 500,
            "limitSearchDepth": True,
            "searchDepthLimit": 1,
            "maxThreads": 2,
            "max5xxRetries": 0,
        },
        "performanceConfig": {"limitPerformance": True, "urlRequestsPerSecond": 10.0},
    }
)
if "retries" in sys.argv[2:]:
    del settings["crawlConfig"]["max5xxRetries"]
json.dump(settings, sys.stdout, indent=2)
