#!/bin/bash
# env.sh HERE: on x86-64 Linux with R and gcc. Fetches the pinned tools and builds every voice in the current folder.
set -euo pipefail
here=$(cd "$1" && pwd); work=$PWD; export HOME=$work
get() { curl -fsSL --retry 3 -o "$2" "$1"; [ -z "${3:-}" ] || echo "$3  $2" | sha256sum -c --quiet -; }
pinned() { [ -n "${OUT:-}" ] || grep "  $1" "$here/fetched.sha256" | sha256sum -c --quiet -; }
mkdir -p dl mm node/node_modules/robots-parser py java php rlib google
get https://github.com/mamba-org/micromamba-releases/releases/download/2.5.0-1/micromamba-linux-64.tar.bz2 dl/mm.tar.bz2 4ae6e5cdff233616c94d4bb69cf77a572d67b0b227073de12c3aa0ff23795ded
tar xf dl/mm.tar.bz2 -C mm
MAMBA_ROOT_PREFIX=$work/root mm/bin/micromamba create -y -q -p "$work/tools" --no-rc -f "$here/tools.lock" > tools.log 2>&1
t=$work/tools/bin
get https://static.rust-lang.org/dist/2026-12-24/rust-1.101.0-x86_64-unknown-linux-gnu.tar.xz dl/rust.tar.xz
pinned dl/rust; mkdir rs && tar xf dl/rust.tar.xz -C rs --strip-components=1 && rs/install.sh --prefix="$work/rust" --disable-ldconfig --components=rustc,cargo,rust-std-x86_64-unknown-linux-gnu > /dev/null && rm -rf rs
get https://registry.npmjs.org/robots-parser/-/robots-parser-3.1.2.tgz dl/rp.tgz; pinned dl/rp; tar xf dl/rp.tgz -C node/node_modules/robots-parser --strip-components=1
get https://files.pythonhosted.org/packages/c0/20/e4382a85e4cf4746d11746481f83360b990165725dd36ba73d55e029e6a9/protego-0.7.0-py3-none-any.whl dl/protego.whl 944638aaee608f6c83fcad442695f3f9381a60be8d5007248f46b00f201fa5fc
get https://files.pythonhosted.org/packages/34/f7/dad972146c6c9fd5b49c2ae50ec9766be669ee18adf8d516d8fd724ba0d3/robotspy-0.13.0-py3-none-any.whl dl/robotspy.whl d65689eb3650d74fd9741bc18e127d9e99c8866b264fdd15b2d93dd865af60f8
for w in protego robotspy; do "$t/python" -m zipfile -e dl/$w.whl py; done
m=https://repo1.maven.org/maven2
get $m/com/github/crawler-commons/crawler-commons/1.6/crawler-commons-1.6.jar java/crawler-commons.jar
get $m/commons-io/commons-io/2.21.0/commons-io-2.21.0.jar java/commons-io.jar
get $m/org/slf4j/slf4j-api/2.0.17/slf4j-api-2.0.17.jar java/slf4j.jar
pinned java/; "$t/javac" -cp 'java/*' -d java "$here/voices/Java.java"
get https://codeload.github.com/spatie/robots-txt/tar.gz/refs/tags/2.7.2 dl/spatie.tgz; pinned dl/spatie; tar xf dl/spatie.tgz -C php --strip-components=1
get https://codeload.github.com/google/robotstxt/tar.gz/22b355ff855419e6a3ff8ff09c0ad7fdb17116f9 dl/google.tgz; tar xf dl/google.tgz -C google --strip-components=1
echo "d05a7fa74c0e8b9fc440d15f4c3ae9a80873c0d950e569de2926303fd75ed473  google/robots.cc
912f3a5c6821f8a9a97269f9598b7f29ac1edf1ee20e173f1dd2d9ca48fb0bd5  google/robots.h" | sha256sum -c --quiet -
g++ -std=c++17 -O2 -Igoogle -isystem tools/include -o google-ref "$here/voices/google.cc" google/robots.cc -Ltools/lib -Wl,-rpath,"$work/tools/lib" -Wl,--no-as-needed -labsl_strings -labsl_strings_internal -labsl_base -labsl_raw_logging_internal -labsl_throw_delegate tools/lib/libstdc++.so.6
cp -r "$here/voices/go" gosrc && (cd gosrc && GOTOOLCHAIN=local GOPATH=$work/gopath CGO_ENABLED=0 "$t/go" mod verify > /dev/null && GOTOOLCHAIN=local GOPATH=$work/gopath CGO_ENABLED=0 "$t/go" build -o ../go-voice .)
cp -r "$here/voices/rust" rustsrc && (cd rustsrc && PATH=$work/rust/bin:$PATH CARGO_HOME=$work/cargo cargo build --release --locked -q && cp target/release/compare ../rust-voice)
Rscript -e 'install.packages(c("robotstxt","spiderbar","base64enc"), lib="rlib", repos="https://cloud.r-project.org", quiet=TRUE)' > r.log 2>&1
R_LIBS=rlib Rscript -e 'for (p in c("robotstxt","spiderbar","base64enc")) cat(p, format(packageVersion(p)), "\n"); stopifnot(packageVersion("robotstxt") == "0.7.15", packageVersion("spiderbar") == "0.2.5")'
# After a change of a version: OUT=DIR env.sh writes the new pins there.
[ -z "${OUT:-}" ] || { cp gosrc/go.mod gosrc/go.sum rustsrc/Cargo.lock "$OUT/"; sha256sum dl/* java/*.jar > "$OUT/fetched.sha256"; }
"$t/python" --version; "$t/node" --version; "$t/go" version; rust/bin/rustc --version; "$t/php" --version | head -1; ls -la google-ref go-voice rust-voice
