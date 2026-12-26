# A real server for this machine that sends exactly the bytes a test scripts,
# for what webfakes cannot send: an interim response, a header value that is
# not UTF-8, a trailer, a body that stops short or a connection that never
# answers. As with local_wire_server(), a test fetches from it through the real
# ssrfr with `fetch_allow_ranges = wire_ranges`.
#
# It listens on three ports, so on three origins, of every interface, since
# serverSocket() takes no address; a test asks for 127.0.0.1 or "localhost".
# CRAN's machines do not run it for that reason.
# Connection number i of a run gets item i of its script, whichever port and
# path it asks for: what was asked is in `requests()`, and one connection too
# many is closed unanswered.

# One item of a script. `head` is the response's header as raw bytes, `body` a
# list of raw vectors, sent with a pause between them so that each is a
# delivery of its own if the machine keeps up. `then` is what follows: "close",
# or "wait", which keeps the connection open until the client gives up.
raw_reply <- function(head = raw(), body = list(), then = "close") {
  list(head = head, body = body, then = then)
}

# The server's process, started by the first test that needs it and shared by
# the rest of the file. A new one replaces one that ended. callr ends it with
# this session.
raw_server_state <- new.env(parent = emptyenv())

raw_server <- function(limit = 60) {
  testthat::skip_on_cran()
  testthat::skip_if_not_installed("callr")
  server <- raw_server_state$server
  if (is.null(server) || !server$process$is_alive()) {
    raw_server_state$server <- raw_server_start(limit)
  }
  raw_server_state$server
}

raw_server_start <- function(limit) {
  dir <- tempfile("raw-server-")
  dir.create(dir)
  # callr comes with testthat; the package does not declare it.
  process <- getExportedValue("callr", "r_bg")(
    function(dir, own) own$raw_server_loop(dir),
    list(dir = dir, own = raw_server_functions())
  )
  ready <- file.path(dir, "ports")
  end <- Sys.time() + limit
  while (!file.exists(ready)) {
    if (!process$is_alive() || Sys.time() > end) {
      stop("the raw server did not start")
    }
    Sys.sleep(0.05)
  }
  hosts <- sprintf("127.0.0.1:%s", readLines(ready))
  run <- 0L
  list(
    process = process,
    hosts = hosts,
    url = function(origin, path = "/") paste0("http://", hosts[[origin]], path),
    # Starts a new run: from here on connections get the items of `script`.
    play = function(script) {
      run <<- run + 1L # nolint: undesirable_operator_linter.
      saveRDS(script, file.path(dir, sprintf("script-%d.rds", run)))
      dir.create(file.path(dir, sprintf("run-%d", run)))
      part <- file.path(dir, "current.part")
      writeLines(as.character(run), part)
      file.rename(part, file.path(dir, "current"))
    },
    # What the connections of this run sent, in order: each a list of `origin`,
    # the number of the port, and `bytes`, all up to the end of the header.
    # A client that gives up can be back before its request is recorded, so
    # this waits for `expected` of them.
    requests = function(expected) {
      end <- Sys.time() + limit
      repeat {
        files <- list.files(file.path(dir, sprintf("run-%d", run)),
                            pattern = "rds$", full.names = TRUE)
        if (length(files) >= expected || Sys.time() > end) {
          return(lapply(sort(files, method = "radix"), readRDS))
        }
        Sys.sleep(0.05)
      }
    }
  )
}

# The functions of the process, in an environment it gets a copy of. It runs
# outside the package, so they use base R and each other only.
raw_server_functions <- function() {
  own <- new.env(parent = globalenv())
  for (name in c("raw_server_loop", "raw_server_taken", "raw_server_listen",
                 "raw_server_head", "raw_server_answer", "raw_server_serve")) {
    f <- get(name)
    environment(f) <- own
    assign(name, f, envir = own)
  }
  own
}

raw_server_loop <- function(dir) {
  found <- raw_server_listen()
  part <- file.path(dir, "ports.part")
  writeLines(as.character(found$ports), part)
  file.rename(part, file.path(dir, "ports"))
  repeat {
    for (origin in which(socketSelect(found$listeners, timeout = 1))) {
      raw_server_serve(dir, origin, found$listeners[[origin]])
    }
  }
}

# Whether something listens on 127.0.0.1 at this port. A wildcard bind can
# succeed beside it, and it would then get this server's connections.
raw_server_taken <- function(port) {
  tryCatch({
    close(suppressWarnings(
      socketConnection("127.0.0.1", port, open = "r+b", timeout = 1)
    ))
    TRUE
  }, error = function(e) FALSE)
}

# Listeners on three free ports.
raw_server_listen <- function() {
  listeners <- list()
  ports <- integer()
  for (port in sample(30000:60000, 200L)) {
    found <- if (length(ports) < 3L && !raw_server_taken(port)) {
      tryCatch(serverSocket(port), error = function(e) NULL)
    }
    if (!is.null(found)) {
      listeners <- c(listeners, list(found))
      ports <- c(ports, port)
    }
  }
  list(listeners = listeners, ports = ports)
}

# The header of a request, or what came when the client left or sent the
# first byte of a TLS handshake.
raw_server_head <- function(con) {
  end <- charToRaw("\r\n\r\n")
  head <- raw()
  repeat {
    byte <- readBin(con, raw(), 1L)
    head <- c(head, byte)
    if (!length(byte) || identical(head, as.raw(0x16)) ||
          identical(utils::tail(head, 4L), end)) {
      return(head)
    }
  }
}

raw_server_answer <- function(con, item) {
  if (length(item$head)) {
    writeBin(item$head, con)
    flush(con)
  }
  for (i in seq_along(item$body)) {
    if (i > 1L) {
      Sys.sleep(0.2)
    }
    writeBin(item$body[[i]], con)
    flush(con)
  }
  if (identical(item$then, "wait")) {
    readBin(con, raw(), 1L)
  }
}

# One connection: record what it asks, then send its item of the script. One
# that comes before the first script is closed.
raw_server_serve <- function(dir, origin, listener) {
  con <- socketAccept(listener, blocking = TRUE, open = "r+b", timeout = 60)
  on.exit(close(con))
  current <- file.path(dir, "current")
  if (!file.exists(current)) {
    return()
  }
  run <- readLines(current)
  log <- file.path(dir, paste0("run-", run))
  i <- length(list.files(log)) + 1L
  bytes <- raw_server_head(con)
  part <- file.path(dir, "request.part")
  saveRDS(list(origin = origin, bytes = bytes), part)
  file.rename(part, file.path(log, sprintf("%05d.rds", i)))
  script <- readRDS(file.path(dir, sprintf("script-%s.rds", run)))
  if (i <= length(script)) {
    # The client may close first, as at its body limit.
    try(suppressWarnings(raw_server_answer(con, script[[i]])), silent = TRUE)
  }
}
