#!/bin/bash
# Build darcs 2.18.6 with the ghc package (GHC 9.14.2) and cabal-install 3.18.2.0.
# The Hackage cache is vendored. This script does not run cabal update and does
# not fetch. cabal 3.18.2.0 still treats every RepoTarballPackage as a download
# when --offline is set, even if the tarball is already in the cache (Cabal
# issue 7125), so the build does not pass --offline. Proxies point at a closed
# local port so a fetch cannot reach Hackage.
# Hackage cborg 0.2.10.0 and serialise 0.2.6.1 reject base 4.22 and containers
# 0.8. The local tarball is those released sources with the upper bounds
# upstream master already allows: base < 4.23 and containers < 0.9.
# Cabal-syntax requires an alex other than 3.5.4.1. Installing that alex and
# probing it can race (ETXTBSY, Cabal-1008). The build retries that once.
set -euo pipefail

ROOT=${1:?usage: darcs-build.sh ROOT}
WORK=$ROOT/work
TREE=$WORK/src/darcs-2.18.6
PREFIX=$ROOT/dest
SRC=$ROOT/incoming/darcs-2.18.6.tar.gz
VENDOR_TAR=$ROOT/incoming/darcs-2.18.6-ghc914-hackage.tar.gz
LOCAL_TAR=$ROOT/incoming/darcs-2.18.6-ghc914-local.tar.gz
VENDOR=$WORK/hackage
LOCAL=$WORK/src/local
FREEZE_SRC=$ROOT/incoming/darcs-2.18.6.cabal.project.freeze
EXPECT_SHA=138948b8ab4f2823fcf82695e06bdea90bdd15d47a2f225ac76f378c217b31b7
VENDOR_SHA=af4a3abbe4928ce5b037e95746d870a064b0bfb5ab4cb3b9536e0253b3617ebb
LOCAL_SHA=a0ca84fa683ec7bbd0524c204e0d5c00a6557612f5ef240f76a49f56240830e2
FREEZE_SHA=76584121bd399bf2ff880b812f36b8dcfb1aa46defe066ee187f2fbab372b588
unset CFLAGS CXXFLAGS LDFLAGS CPPFLAGS RPM_OPT_FLAGS RPM_LD_FLAGS || true
export CABAL_DIR=$ROOT/work/cabal-dir
export TMPDIR=$ROOT/work/tmp
export TEMP=$TMPDIR
export TMP=$TMPDIR
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export http_proxy=http://127.0.0.1:9
export https_proxy=http://127.0.0.1:9
export HTTP_PROXY=http://127.0.0.1:9
export HTTPS_PROXY=http://127.0.0.1:9
export all_proxy=http://127.0.0.1:9
export ALL_PROXY=http://127.0.0.1:9
unset LD_LIBRARY_PATH || true
unset GHC_PACKAGE_PATH || true

mkdir -p "$TMPDIR" "$WORK/logs" "$WORK/src" "$WORK/proof" "$WORK/bin" "$PREFIX/bin" "$CABAL_DIR"
phase() { printf 'DARCS218PKG_PHASE %s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
failed=0
fail() { failed=1; printf 'DARCS218PKG_FAILED: %s\n' "$*"; exit 1; }
trap 'rc=$?; if [ "$rc" -ne 0 ] && [ "$failed" != 1 ]; then printf "DARCS218PKG_FAILED: exit %s\n" "$rc"; fi' EXIT

clean=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v -e '\.ghcup' -e '\.cabal' -e '/ghc98-work/' -e '/darcs218-work/' -e '/ghc914-rebuild/' | paste -sd: -)
export PATH="$clean"
hash -r
CABAL=$(command -v cabal || true)
GHC=$(command -v ghc || true)
GHC_PKG=$(command -v ghc-pkg || true)
HSC2HS=$(command -v hsc2hs || true)
[ -n "$CABAL" ] && [ -x "$CABAL" ] || fail "cabal missing"
[ -n "$GHC" ] && [ -x "$GHC" ] || fail "ghc missing"
[ -n "$GHC_PKG" ] && [ -x "$GHC_PKG" ] || fail "ghc-pkg missing"
[ -n "$HSC2HS" ] && [ -x "$HSC2HS" ] || fail "hsc2hs missing"
command -v g++ >/dev/null || fail "g++ missing"
command -v ld.lld >/dev/null || fail "ld.lld missing"
CABAL=$(readlink -f "$CABAL")
GHC=$(readlink -f "$GHC")
GHC_PKG=$(readlink -f "$GHC_PKG")
HSC2HS=$(readlink -f "$HSC2HS")
export PATH="$(dirname "$CABAL"):$(dirname "$GHC"):$PATH"
hash -r
got=$(sha256sum "$SRC" | awk '{print $1}')
[ "$got" = "$EXPECT_SHA" ] || fail "darcs tarball sha $got"
vendor_got=$(sha256sum "$VENDOR_TAR" | awk '{print $1}')
[ "$vendor_got" = "$VENDOR_SHA" ] || fail "hackage cache sha $vendor_got"
local_got=$(sha256sum "$LOCAL_TAR" | awk '{print $1}')
[ "$local_got" = "$LOCAL_SHA" ] || fail "local cborg/serialise sha $local_got"
freeze_got=$(sha256sum "$FREEZE_SRC" | awk '{print $1}')
[ "$freeze_got" = "$FREEZE_SHA" ] || fail "freeze sha $freeze_got"
ver=$("$GHC" --numeric-version | tr -d '[:space:]')
[ "$ver" = "9.14.2" ] || fail "ghc is $ver"
cver=$("$CABAL" --numeric-version | tr -d '[:space:]')
[ "$cver" = "3.18.2.0" ] || fail "cabal is $cver"
# hsc2hs on PATH is the ghc package wrapper. -pgmCmmP plus -optCmmP-E
# compiles atomic-counter's Counter.cmm on both ghc914 9.14.2-1 and 9.14.2-2.
libdir=$("$GHC" --print-libdir)
hostgcc=$(dirname "$libdir")/bin/host-gcc
[ -x "$hostgcc" ] || fail "host-gcc missing: $hostgcc"
cat > "$WORK/bin/ghc" << EOF
#!/bin/sh
exec $(printf '%q' "$GHC") -pgmCmmP $(printf '%q' "$hostgcc") -optCmmP-E "\$@"
EOF
cat > "$WORK/bin/ghc-pkg" << EOF
#!/bin/sh
exec $(printf '%q' "$GHC_PKG") "\$@"
EOF
cat > "$WORK/bin/hsc2hs" << EOF
#!/bin/sh
exec $(printf '%q' "$HSC2HS") "\$@"
EOF
chmod 755 "$WORK/bin/ghc" "$WORK/bin/ghc-pkg" "$WORK/bin/hsc2hs"
export PATH="$WORK/bin:$PATH"
hash -r
command -v hsc2hs | grep -F -q "$WORK/bin/hsc2hs" || fail "PATH hsc2hs is $(command -v hsc2hs)"
phase "tools ghc $ver cabal $cver"

if [ ! -f "$VENDOR/zlib/0.7.1.1/zlib-0.7.1.1.tar.gz" ]; then
	phase "unpack hackage cache"
	rm -rf "$VENDOR"
	mkdir -p "$VENDOR"
	tar -C "$VENDOR" -xzf "$VENDOR_TAR"
fi
if [ ! -f "$VENDOR/01-index.tar" ]; then
	[ -f "$VENDOR/01-index.tar.gz" ] || fail "01-index.tar.gz missing"
	gzip -dc "$VENDOR/01-index.tar.gz" > "$VENDOR/01-index.tar.partial"
	mv "$VENDOR/01-index.tar.partial" "$VENDOR/01-index.tar"
fi
[ -f "$VENDOR/01-index.tar" ] || fail "vendored hackage index missing"
[ -f "$VENDOR/01-index.cache" ] || fail "vendored index cache missing"
[ -f "$VENDOR/01-index.tar.idx" ] || fail "vendored index idx missing"
[ -f "$VENDOR/zlib/0.7.1.1/zlib-0.7.1.1.tar.gz" ] || fail "vendored zlib tarball missing"
# Cabal-7160: a missing 01-index.cache is fatal, and cabal rebuilds the
# cache when the tar is newer. Keep the shipped cache.
touch "$VENDOR/01-index.cache" "$VENDOR/01-index.tar.idx"

if [ ! -f "$TREE/darcs.cabal" ]; then
	phase "unpack source"
	tar -C "$WORK/src" -xzf "$SRC"
fi
[ -f "$TREE/darcs.cabal" ] || fail "source unpack failed"
[ -f "$TREE/release/distributed-version" ] || fail "release version file missing"
if [ ! -f "$LOCAL/cborg-0.2.10.0/cborg.cabal" ] || [ ! -f "$LOCAL/serialise-0.2.6.1/serialise.cabal" ]; then
	phase "unpack local cborg serialise"
	rm -rf "$LOCAL"
	mkdir -p "$LOCAL"
	tar -C "$LOCAL" -xzf "$LOCAL_TAR"
fi
grep -q '< 4.23' "$LOCAL/cborg-0.2.10.0/cborg.cabal" || fail "cborg base bound was not widened"
grep -q '< 0.9' "$LOCAL/serialise-0.2.6.1/serialise.cabal" || fail "serialise containers bound was not widened"
rm -f "$TREE/cabal.project" "$TREE/cabal.project.freeze" "$TREE/cabal.project.local"

cat > "$TREE/cabal.project" <<'EOF'
packages:
  .
  ../local/cborg-0.2.10.0
  ../local/serialise-0.2.6.1

tests: False
benchmarks: False
shared: False
executable-dynamic: False

package darcs
  flags: +executable +terminfo +threaded -static -rts -warn-as-error
EOF
cp -a "$FREEZE_SRC" "$TREE/cabal.project.freeze"

if [ ! -f "$CABAL_DIR/packages/hackage.haskell.org/01-index.tar" ] \
	|| [ ! -f "$CABAL_DIR/packages/hackage.haskell.org/zlib/0.7.1.1/zlib-0.7.1.1.tar.gz" ]
then
	phase "fill package cache"
	rm -rf "$CABAL_DIR/packages"
	mkdir -p "$CABAL_DIR/packages/hackage.haskell.org"
	cp -a "$VENDOR/." "$CABAL_DIR/packages/hackage.haskell.org/"
fi
if [ ! -f "$CABAL_DIR/config" ]; then
	"$CABAL" user-config init --force
fi

phase "plan"
cd "$TREE"
if ! "$CABAL" build --dry-run -j8 --with-compiler="$WORK/bin/ghc" \
	--with-hc-pkg="$WORK/bin/ghc-pkg" \
	--with-hsc2hs="$WORK/bin/hsc2hs" \
	--disable-tests --disable-benchmarks exe:darcs \
	> "$WORK/logs/cabal-dry-run.log" 2>&1
then
	fail "cabal dry-run: $(tail -c 900 "$WORK/logs/cabal-dry-run.log" | tr '\n' ' ')"
fi
if grep -q 'requires download' "$WORK/logs/cabal-dry-run.log"; then
	fail "plan still wants a download"
fi
if ! grep -q 'darcs-2.18.6 (exe:darcs)' "$WORK/logs/cabal-dry-run.log"; then
	fail "plan missing darcs executable"
fi

phase "build"
cabal_build() {
	"$CABAL" build -j8 --with-compiler="$WORK/bin/ghc" \
		--with-hc-pkg="$WORK/bin/ghc-pkg" \
		--with-hsc2hs="$WORK/bin/hsc2hs" \
		--disable-tests --disable-benchmarks exe:darcs \
		> "$WORK/logs/cabal-build.log" 2>&1
}
if ! cabal_build; then
	if grep -Eq 'could not be determined|Text file busy' "$WORK/logs/cabal-build.log"; then
		phase "retry build after alex version probe race"
		sleep 2
		if ! cabal_build; then
			fail "cabal build: $(tail -c 1800 "$WORK/logs/cabal-build.log" | tr '\n' ' ')"
		fi
	else
		fail "cabal build: $(tail -c 1800 "$WORK/logs/cabal-build.log" | tr '\n' ' ')"
	fi
fi
bin=$("$CABAL" list-bin --with-compiler="$WORK/bin/ghc" --with-hc-pkg="$WORK/bin/ghc-pkg" --with-hsc2hs="$WORK/bin/hsc2hs" exe:darcs | tr -d '[:space:]')
[ -x "$bin" ] || fail "list-bin produced '$bin'"
cp -f "$bin" "$PREFIX/bin/darcs"
chmod 755 "$PREFIX/bin/darcs"

pver=$("$PREFIX/bin/darcs" --version | awk 'NR==1{print; exit}')
printf '%s\n' "$pver" | grep -qx '2.18.6 (release)' || fail "darcs version line '$pver'"

mkdir -p "$PREFIX/share/man/man1"
"$PREFIX/bin/darcs" help manpage > "$PREFIX/share/man/man1/darcs.1"
grep -q '^\.TH DARCS 1' "$PREFIX/share/man/man1/darcs.1" || fail "man page missing header"
chmod 644 "$PREFIX/share/man/man1/darcs.1"

mkdir -p "$PREFIX/share/bash-completion/completions" "$PREFIX/share/zsh/site-functions" "$PREFIX/share/doc/darcs"
cp -a "$TREE/contrib/darcs_completion" "$PREFIX/share/bash-completion/completions/darcs"
cp -a "$TREE/contrib/_darcs.zsh" "$PREFIX/share/zsh/site-functions/_darcs"
chmod 644 "$PREFIX/share/bash-completion/completions/darcs" "$PREFIX/share/zsh/site-functions/_darcs"
cp -a "$TREE/README.md" "$TREE/CHANGELOG.md" "$TREE/COPYING" "$PREFIX/share/doc/darcs/"

proof=$WORK/proof/repo
rm -rf "$proof"
mkdir -p "$proof"
(
	cd "$proof"
	"$PREFIX/bin/darcs" init
	printf 'hello\n' > file.txt
	"$PREFIX/bin/darcs" add file.txt
	"$PREFIX/bin/darcs" record -a -m 'add file' --author 'Packager <packager@example.com>'
	"$PREFIX/bin/darcs" log --last 1 > "$WORK/proof/log.txt"
)
grep -q 'add file' "$WORK/proof/log.txt" || fail "record did not show the patch"

{
	printf 'darcs_version=%s\n' "$pver"
	printf 'darcs_bin=%s\n' "$PREFIX/bin/darcs"
	printf 'ghc_numeric_version=%s\n' "$ver"
	printf 'cabal_numeric_version=%s\n' "$cver"
	printf 'built_from=%s\n' "$bin"
	printf 'flags=+executable +terminfo +threaded -static -rts -warn-as-error\n'
	printf 'offline=vendored-cache\n'
	printf 'cabal_offline_flag=no\n'
	printf 'network_policy=proxy-127.0.0.1:9\n'
	printf 'source_sha256=%s\n' "$EXPECT_SHA"
} > "$WORK/logs/darcs-build.log"
phase "repo ok"
printf 'DARCS218PKG_DONE %s %s\n' "$PREFIX/bin/darcs" "$pver"
