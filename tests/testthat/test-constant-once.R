# The tables kept once per session (R/constant-once.R, #167).

builders <- c(
  engine_reader_table_v1 = "engine_reader_table_build_v1",
  engine_reader_group_selection_v1 = "engine_reader_group_selection_build_v1",
  agent_preset_behaviors_v1 = "agent_preset_behaviors_build_v1",
  engine_policy_table_v1 = "engine_policy_table_build_v1",
  crawler_token_statements = "crawler_token_statements_build"
)

test_that("a kept table is what its builder gives, on every call", {
  inside <- function(name) get(name, envir = asNamespace("robotstxtr"))
  for (name in names(builders)) {
    fresh <- inside(builders[[name]])()
    expect_identical(inside(name)(), fresh, label = name)
    expect_identical(inside(name)(), fresh, label = name)
  }
  expect_setequal(intersect(ls(constant_tables), names(builders)),
                  names(builders))
  expect_identical(setdiff(ls(constant_tables), names(builders)), character())
})

test_that("a table is built once, and a failed build is not kept", {
  on.exit(rm(list = "a_test_table", envir = constant_tables))
  seen <- new.env(parent = emptyenv())
  seen$built <- 0L
  build <- function() {
    seen$built <- seen$built + 1L
    if (seen$built == 1L) stop("not yet")
    data.frame(n = seen$built)
  }
  expect_error(constant_once("a_test_table", build), "not yet")
  expect_identical(constant_once("a_test_table", build)$n, 2L)
  expect_identical(constant_once("a_test_table", build)$n, 2L)
})

test_that("a caller who changes a contract changes only their copy", {
  before <- robots_engine_contract_v1()
  mine <- robots_engine_contract_v1()
  mine$policy_table$policy_action <- "mine"
  mine$readers$behaviors$note[[1L]] <- "mine"
  expect_identical(robots_engine_contract_v1(), before)
})

test_that("tables are kept as bytes, so a change in place stays the caller's", {
  # A package such as data.table writes into the vectors it is given. Reading
  # bytes makes new vectors on each call, so none is shared.
  robots_engine_contract_v1()
  crawler_token_statements()
  for (name in names(builders)) {
    expect_type(constant_tables[[name]], "raw")
  }
})
