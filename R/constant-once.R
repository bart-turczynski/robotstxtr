# Tables that never change within a session, each built on its first use: the
# contract, and so every v1 result, holds several, and one call must not pay
# for building them (#167). Only for a builder without arguments whose value
# rests on nothing but the package's own code: not on the matcher registry, an
# option, the locale or a file.
constant_tables <- new.env(parent = emptyenv())

constant_once <- function(name, build) {
  if (is.null(constant_tables[[name]])) {
    constant_tables[[name]] <- build()
  }
  constant_tables[[name]]
}
