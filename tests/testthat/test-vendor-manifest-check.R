# The fail-closed vendored-tree verifiers, Yandex's and Bing's twin, on a
# synthetic tree and DCF manifest in a temp dir: the check of the real
# vendored trees runs in the gate (dev/verify-*-vendor.R), and its tamper
# cases in tools/ci/vendor-and-legal/. A missing, extra or changed file
# fails, and so does a malformed manifest.

vendor_verifiers <- list(
  yandex = list(verify = verify_yandex_vendor_tree,
                read = read_yandex_vendor_manifest,
                class = "yandex_vendor_verification",
                installed = yandex_vendor_manifest_path),
  bing = list(verify = verify_bing_vendor_tree,
              read = read_bing_vendor_manifest,
              class = "bing_vendor_verification",
              installed = bing_vendor_manifest_path)
)

# The verifiers hash with tools::sha256sum(), new in R 4.5.0.
has_sha256 <- function() {
  getRversion() >= "4.5.0"
}

# The caller removes `dir`.
vendor_fixture <- function() {
  dir <- tempfile("robotstxtr-vendor-")
  root <- file.path(dir, "tree")
  contents <- c("include/a.h" = "alpha", "src/b.cc" = "beta",
                "LICENSE" = "license")
  for (rel in names(contents)) {
    dir.create(dirname(file.path(root, rel)), recursive = TRUE,
               showWarnings = FALSE)
    writeLines(contents[[rel]], file.path(root, rel))
  }
  sha <- if (has_sha256()) {
    ascii_lower(unname(tools::sha256sum(file.path(root, names(contents)))))
  } else {
    rep("00", length(contents))
  }
  records <- paste0("File: vx/", names(contents), "\nSha256: ", sha, "\n")
  header <- "Manifest: synthetic\nVendorRoot: vx\n"
  manifest <- file.path(dir, "MANIFEST.dcf")
  writeLines(c(header, records), manifest)
  list(dir = dir, root = root, manifest = manifest, header = header,
       records = records)
}

write_manifest <- function(fx, lines) {
  path <- tempfile("manifest-", fx$dir)
  writeLines(lines, path)
  path
}

test_that("each shipped manifest is installed and reads", {
  for (v in vendor_verifiers) {
    parsed <- v$read(v$installed())
    expect_gt(nrow(parsed$files), 0L)
    expect_true(nzchar(parsed$vendor_root))
  }
})

test_that("a matching tree passes; missing, extra and changed files fail", {
  for (v in vendor_verifiers) {
    fx <- vendor_fixture()
    on.exit(unlink(fx$dir, recursive = TRUE), add = TRUE)
    if (!has_sha256()) {
      expect_error(v$verify(fx$root, fx$manifest),
                   "tools::sha256sum\\(\\) is required")
      next
    }
    res <- v$verify(fx$root, fx$manifest)
    expect_s3_class(res, v$class)
    expect_true(res$ok)
    expect_identical(res$matched, sort(c("include/a.h", "src/b.cc",
                                         "LICENSE")))
    writeLines("changed", file.path(fx$root, "src/b.cc"))
    unlink(file.path(fx$root, "LICENSE"))
    writeLines("extra", file.path(fx$root, "src/owned.cpp"))
    res <- v$verify(fx$root, fx$manifest)
    expect_false(res$ok)
    expect_identical(res$mismatched, "src/b.cc")
    expect_identical(res$missing, "LICENSE")
    expect_identical(res$extra, "src/owned.cpp")
  }
})

test_that("a malformed manifest or a missing tree aborts", {
  for (v in vendor_verifiers) {
    fx <- vendor_fixture()
    on.exit(unlink(fx$dir, recursive = TRUE), add = TRUE)
    expect_error(v$verify(file.path(fx$dir, "nowhere"), fx$manifest),
                 "Vendor tree directory not found")
    expect_error(v$read(""), "Vendor manifest not found")
    cases <- list(
      "missing required field\\(s\\): VendorRoot" =
        c("Manifest: x\n", fx$records),
      "exactly one identity/header record" =
        c(fx$header, "Manifest: second\nVendorRoot: vx\n", fx$records),
      "non-empty VendorRoot" =
        c("Manifest: x\nVendorRoot: \n", fx$records),
      "non-empty Sha256" =
        c(fx$header, "File: vx/new.h\nSha256: \n"),
      "duplicate vendored file path" =
        c(fx$header, fx$records, fx$records[[1L]])
    )
    for (pattern in names(cases)) {
      expect_error(v$read(write_manifest(fx, cases[[pattern]])), pattern)
    }
    outside <- write_manifest(fx, c(fx$header, "File: other/a.h\nSha256: ab\n"))
    expect_error(v$verify(fx$root, outside),
                 "Manifest file\\(s\\) outside VendorRoot 'vx': other/a.h")
  }
})
