# Acquiring the robots.txt of every origin a call needs, each once (#58;
# design/PRD.md section 6.5).
#
# robots_fetch(), allowed_by_robots_url() and robots_evaluate_url_v1() read
# their URLs and decide which rows may cause a request, each by its own rules;
# this module turns those rows into requests and maps the results back.

# `origin` is each input's robots.txt URL and `eligible` whether that input may
# cause a request (no NA; an eligible input has an origin). Each distinct origin
# among the eligible inputs is fetched once, in the order it is first seen
# there, all under one policy (acquire_policy()). An ineligible input stays
# without a source, also when its origin is fetched for another input. Returns,
# per source, `source_ids` (`robots_1` and so on), `robots_urls` and `results`
# (acquire_robots()), per input `source_index` and `source_id`, NA without a
# source, and the `policy`, NULL when nothing was fetched.
acquire_batch <- function(origin, eligible, settings, capture = NULL) {
  robots_urls <- unique(origin[eligible])
  n <- length(robots_urls)
  source_ids <- if (n > 0L) paste0("robots_", seq_len(n)) else character()
  results <- vector("list", n)
  policy <- if (n > 0L) acquire_policy(settings)
  for (i in seq_len(n)) {
    results[[i]] <- acquire_robots(
      robots_urls[[i]], settings, capture = capture,
      source_id = source_ids[[i]], policy = policy
    )
  }
  source_index <- rep(NA_integer_, length(origin))
  source_index[eligible] <- match(origin[eligible], robots_urls)
  list(
    source_ids = source_ids, robots_urls = robots_urls, results = results,
    source_index = source_index, source_id = source_ids[source_index],
    policy = policy
  )
}
