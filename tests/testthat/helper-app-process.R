# A webfakes app served from its own R session, already listening on return
# and stopped when `env` ends. callr gives that session 3 seconds to start
# and webfakes cannot change that, but a busy machine can need 30. Trying
# again does not help there, so the one start gets `limit` seconds: callr's
# wait is replaced for this call, and webfakes' own wait for the app to
# listen is an argument. An app that cannot start still fails at once.
# callr is looked up at run time: it comes with testthat, and the package
# does not declare it.
local_started_app <- function(app, env = parent.frame(), limit = 60) {
  force(env)
  wait_ms <- as.integer(limit * 1000)
  session <- getExportedValue("callr", "r_session")
  testthat::with_mocked_bindings(
    webfakes::local_app_process(app, start = TRUE, process_timeout = wait_ms,
                                .local_envir = env),
    r_session = list(
      new = function(...) session$new(..., wait_timeout = wait_ms)
    ),
    .package = "callr"
  )
}
