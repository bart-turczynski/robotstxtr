# The text that Cloudflare puts above a site's own robots.txt, between two
# comment lines of its own (#279). The owner can't edit it in the site's file,
# so the rows that name one of its lines say whose it is and give advice for the
# lines outside it. Someone can also have pasted it, so they say "marked as
# Cloudflare's".
#
# Source on developers.cloudflare.com, dated 2026-11-02, read on 2027-01-01:
# /bots/additional-configurations/managed-robots-txt/
# The page doesn't say what turning the setting off does.

# The two lines, byte for byte ("content" and "Content").
cloudflare_markers <- c(first = "# BEGIN Cloudflare Managed content",
                        last = "# END Cloudflare Managed Content")

# The lines of the first and the last marker in `raw_lines`, NULL for a file
# that hasn't got each of them once, in that order.
cloudflare_block <- function(raw_lines) {
  size <- lengths(raw_lines)
  at <- lapply(cloudflare_markers, function(marker) {
    bytes <- charToRaw(marker)
    near <- which(size == length(bytes))
    near[vapply(raw_lines[near], identical, NA, bytes)]
  })
  if (any(lengths(at) != 1L) || at$first > at$last) {
    return(NULL)
  }
  unlist(at)
}

# Whether each of `line` stands between the markers `block`
# (cloudflare_block()).
cloudflare_holds <- function(block, line) {
  if (is.null(block)) {
    return(logical(length(line)))
  }
  line > block[["first"]] & line < block[["last"]]
}

# Where the setting is, as the page gives it.
cloudflare_setting <- paste(
  "In Cloudflare's Security Settings, see \"Enable Bot Preference Sync\"",
  "under \"AI Crawler and Agent access policies\"."
)

# The sentence for a later group of a crawler that one on `line`, in the marked
# text, names too. It takes the place of advice to put the groups together.
cloudflare_group_note <- function(line) {
  sprintf("Line %d is in text marked as Cloudflare's.", line)
}

# A function of an Allow and a Disallow, by line, with the pattern `value`, and
# of the crawlers to name: how to block them again although the Allow, in the
# marked text, wins the tie. NULL where that isn't known. `/*` is longer than
# `/` for Google and Bing. The package's Yandex and RFC 9309 matchers omit
# the `*`. A longer Allow of every path would tie it, and one can follow what
# was read of the file.
cloudflare_block_again <- function(doc) {
  rules <- doc$groups$rules
  exceptions <- rules$value[rules$type == "allow" &
                              nchar(rules$value, "bytes") > 1L]
  known <- !doc$body_truncated && !doc$over_window &&
    !any(wildcard_every_path(exceptions)) &&
    lines_fit_size_limits(length(doc$stored_bytes), bytes = 1)
  function(allow, disallow, value, who) {
    if (!known || value != "/" || !cloudflare_holds(doc$marked, allow) ||
          cloudflare_holds(doc$marked, disallow)) {
      return(NULL)
    }
    sprintf(paste(
      "To block %s, write `Disallow: /*` on line %d: it is longer than",
      "`Allow: /`, so it wins in the package's Google and Bing matchers, but",
      "not in its Yandex matcher.%s %s"
    ), who, disallow, if (length(exceptions) > 0L) {
      " Other Allow rules can still open paths."
    } else "", cloudflare_setting)
  }
}

# The disallow_tied_by_allow rows `tied` (tied_disallow_diagnostics()), with
# what they add where one of the two lines stands in the marked text.
cloudflare_tied <- function(tied, doc) {
  if (is.null(doc$marked) || length(tied) == 0L) {
    return(tied)
  }
  rules <- doc$groups$rules
  again <- cloudflare_block_again(doc)
  lines <- vapply(tied, `[[`, integer(1L), "line")
  values <- rules$value[match(lines, rules$line)]
  Map(function(row, value) {
    marked <- cloudflare_holds(doc$marked, c(row$allow_line, row$line))
    note <- if (all(marked)) {
      "Both lines are in text marked as Cloudflare's."
    } else if (marked[[1L]]) {
      c(sprintf("Line %d is in text marked as Cloudflare's.", row$allow_line),
        again(row$allow_line, row$line, value, "these crawlers"))
    } else if (marked[[2L]]) {
      paste("The Disallow is in text marked as Cloudflare's.",
            "For this Disallow to take effect, the site's own Allow has to",
            "change.")
    }
    row$message <- paste(c(row$message, note), collapse = " ")
    row
  }, tied, values)
}
