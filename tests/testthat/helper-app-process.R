# A webfakes app served from its own R session, already listening on return.
# callr gives that session 3 seconds to start, which webfakes cannot change,
# and a busy machine can need 10. So a failed start is tried again for up to
# `limit` seconds. webfakes starts the session only when its port or URL is
# first asked for, outside any retry around local_app_process(), so
# `start = TRUE` starts it here. `launch` stands in for webfakes in the
# helper's own test.
local_started_app <- function(app, env = parent.frame(), limit = 60,
                              launch = webfakes::local_app_process) {
  began <- proc.time()[["elapsed"]]
  repeat {
    process <- tryCatch(
      launch(app, start = TRUE, .local_envir = env),
      error = function(e) {
        if (proc.time()[["elapsed"]] - began >= limit) stop(e)
        NULL
      }
    )
    if (!is.null(process)) {
      return(process)
    }
  }
}
