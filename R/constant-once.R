# Tables that never change within a session, each built on its first use: the
# contract, and so every v1 result, holds several, and one call must not pay
# for building them (#167). Only for a builder without arguments whose value
# rests on nothing but the package's own code: not on the matcher registry, an
# option, the locale or a file. Kept as bytes and read anew on each call: the
# tables reach callers in the contract, and a package that changes a table in
# place, as data.table does, must reach only the caller's own.
constant_tables <- new.env(parent = emptyenv())

constant_once <- function(name, build) {
  if (is.null(constant_tables[[name]])) {
    constant_tables[[name]] <- serialize(build(), NULL)
  }
  unserialize(constant_tables[[name]])
}
