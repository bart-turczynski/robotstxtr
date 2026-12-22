skip_if_not_installed("jsonlite")
source(file.path(spec_dir(), "adapter.R"), local = TRUE)

bing_fields <- spec_read_json(file.path(spec_dir(), "families",
                                        "bing-token-fields.json"))
field_tokens <- c("bingbot", "adidxbot", "OtherBot")
spellings <- c("Disallow", "Disalow", "Dissallow")

field_body <- function(field) {
  charToRaw(paste0("User-agent: bingbot\nUser-agent: adidxbot\n",
                   "User-agent: OtherBot\n", field, ": /x\n"))
}

field_rules <- function(rules) {
  stopifnot(spec_is_array(rules))
  lapply(rules, function(rule) {
    rule[[3L]] <- replay_bytes(rule[[3L]])
    rule
  })
}

# The local matrix in design/portable-robots-spec.md uses named groups.
# Tester support for individual spellings is limited to section 9.2.4 of
# design/robotstxtbing-v2-spec.md. The explanations are local assertions.
test_that("the field family covers each spelling and token exactly once", {
  family <- bing_fields
  expect_identical(replay_bytes(family$document$body_hex),
                   field_body("Disallow"))
  expect_identical(family$document$target, "https://example.com/x")
  expect_true(family$profiles$bing$token_inventory)
  ids <- vapply(family$variants, "[[", character(1L), "id")
  expect_identical(vapply(family$cases, "[[", character(1L), "variant"), ids)
  expect_identical(vapply(family$variants, "[[", character(1L), "field"),
                   rep(spellings, each = 3L))
  expect_identical(vapply(family$variants, "[[", character(1L), "token"),
                   rep(field_tokens, 3L))
  expect_identical(anyDuplicated(ids), 0L)
  fields <- c("decision", "reason", "group_token", "matched_line",
              "groups", "reading", "selected", "rules")
  for (i in seq_along(ids)) {
    case <- family$cases[[i]]
    edit <- family$variants[[i]]
    expect_setequal(names(edit), c("id", "field", "token"))
    expect_setequal(names(case), c("variant", "reader", "source", fields))
    request <- list(
      version = family$version, id = ids[i], reader = case$reader,
      token = edit$token, recipe = family$recipe, url = family$document$target,
      body_hex = paste(as.character(field_body(edit$field)), collapse = "")
    )
    response <- jsonlite::parse_json(replay_json(replay_adapter(request)),
                                     simplifyVector = FALSE)
    response$rules <- field_rules(response$rules)
    case$rules <- field_rules(case$rules)
    expect_identical(response[fields], case[fields], info = ids[i])
  }
})

test_that("batch order and repeated tokens preserve each scalar trace", {
  for (field in spellings) {
    evaluate <- function(tokens) {
      robots_evaluate_text_v1(
        field_body(field), rep(bing_fields$document$target, length(tokens)),
        robots_product_token = tokens, reader = "bing"
      )$results
    }
    scalar <- lapply(field_tokens, evaluate)
    for (order in list(1:3, 3:1, c(2L, 3L, 1L, 3L, 2L, 1L))) {
      batch <- evaluate(field_tokens[order])
      expect_equal(nrow(batch), length(order))
      for (key in c("url_decision", "reason", "group_token", "matched_line",
                    "matched_rule_type", "matched_rule_value_raw")) {
        expect_true(key %in% names(batch))
        expected <- do.call(c, lapply(scalar[order], "[[", key))
        expect_identical(batch[[key]], expected, info = paste(field, key))
      }
    }
  }
})

test_that("the adapter preserves rule bytes and unavailable inventories", {
  body <- c(charToRaw("User-agent: OtherBot\nDisallow: /"), as.raw(255L))
  expect_identical(replay_bing(body, "OtherBot")$rules,
                   list(list(2L, "disallow", "2fff")))
  over <- charToRaw(sprintf("User-agent: OtherBot\nDisallow: /%s",
                            strrep("a", 70000L)))
  trace <- replay_bing(over, "OtherBot")
  for (key in c("groups", "selected", "rules")) {
    expect_identical(trace[[key]], "unsupported")
  }
})
