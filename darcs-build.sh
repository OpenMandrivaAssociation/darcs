#!/bin/bash
# Build darcs 2.18.6 with packaged ghc98 (GHC 9.8.4) and cabal-install 3.12.1.0.
# The Hackage cache is vendored. This script does not run cabal update and does
# not fetch. cabal 3.12 treats every RepoTarballPackage as a download when
# --offline is set, even if the tarball is already in the cache (Cabal issue
# 7125), so the build does not pass --offline. Proxies point at a closed local
# port so a fetch cannot reach Hackage.
set -euo pipefail

ROOT=${1:?usage: darcs-build.sh ROOT}
WORK=$ROOT/work
TREE=$WORK/src/darcs-2.18.6
PREFIX=$ROOT/dest
SRC=$ROOT/incoming/darcs-2.18.6.tar.gz
VENDOR_TAR=$ROOT/incoming/darcs-2.18.6-hackage.tar.gz
VENDOR=$WORK/hackage
FREEZE_SRC=$ROOT/incoming/darcs-2.18.6.cabal.project.freeze
EXPECT_SHA=138948b8ab4f2823fcf82695e06bdea90bdd15d47a2f225ac76f378c217b31b7
VENDOR_SHA=e7685d6dcdfe17882edc83478cd2b1b544c14a17f9fc140665fa6cf41dfb30f3
FREEZE_SHA=f6913c101d5c2ee3a8afe16b09ebced074d6fe4814099c0ec870f0ef205c7501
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

clean=$(printf '%s' "$PATH" | tr ':' '\n' | grep -v -e '\.ghcup' -e '\.cabal' -e '/ghc98-work/' -e '/darcs218-work/' | paste -sd: -)
export PATH="$clean"
hash -r
CABAL=$(command -v cabal || true)
GHC=$(command -v ghc98 || true)
[ -n "$CABAL" ] && [ -x "$CABAL" ] || fail "cabal missing"
[ -n "$GHC" ] && [ -x "$GHC" ] || fail "ghc98 missing"
command -v g++ >/dev/null || fail "g++ missing"
command -v ld.lld >/dev/null || fail "ld.lld missing"
CABAL=$(readlink -f "$CABAL")
GHC=$(readlink -f "$GHC")
export PATH="$(dirname "$CABAL"):$(dirname "$GHC"):$PATH"
hash -r
got=$(sha256sum "$SRC" | awk '{print $1}')
[ "$got" = "$EXPECT_SHA" ] || fail "darcs tarball sha $got"
vendor_got=$(sha256sum "$VENDOR_TAR" | awk '{print $1}')
[ "$vendor_got" = "$VENDOR_SHA" ] || fail "hackage cache sha $vendor_got"
freeze_got=$(sha256sum "$FREEZE_SRC" | awk '{print $1}')
[ "$freeze_got" = "$FREEZE_SHA" ] || fail "freeze sha $freeze_got"
ver=$("$GHC" --numeric-version | tr -d '[:space:]')
[ "$ver" = "9.8.4" ] || fail "ghc is $ver"
cver=$("$CABAL" --numeric-version | tr -d '[:space:]')
[ "$cver" = "3.12.1.0" ] || fail "cabal is $cver"
libdir=$("$GHC" --print-libdir)
hsc2hs=$(dirname "$libdir")/bin/hsc2hs
[ -x "$hsc2hs" ] || fail "hsc2hs missing: $hsc2hs"
[ -f "$libdir/template-hsc.h" ] || fail "hsc2hs template missing: $libdir/template-hsc.h"
cat > "$WORK/bin/hsc2hs" << EOF
#!/bin/sh
exec $(printf '%q' "$hsc2hs") --template=$(printf '%q' "$libdir/template-hsc.h") --lflag=-fuse-ld=lld "\$@" -I$(printf '%q' "$libdir/include/")
EOF
chmod 755 "$WORK/bin/hsc2hs"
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
# cabal 3.12 dies with Cabal-7160 if 01-index.cache is missing, and it
# rebuilds the cache when the tar is newer. Keep the shipped cache.
touch "$VENDOR/01-index.cache" "$VENDOR/01-index.tar.idx"

if [ ! -f "$TREE/darcs.cabal" ]; then
	phase "unpack source"
	tar -C "$WORK/src" -xzf "$SRC"
fi
[ -f "$TREE/darcs.cabal" ] || fail "source unpack failed"
[ -f "$TREE/release/distributed-version" ] || fail "release version file missing"
rm -f "$TREE/cabal.project" "$TREE/cabal.project.freeze" "$TREE/cabal.project.local"

cat > "$TREE/cabal.project" <<'EOF'
packages: .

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
if ! "$CABAL" build --dry-run -j8 --with-compiler="$GHC" \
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
if ! "$CABAL" build -j8 --with-compiler="$GHC" \
	--with-hsc2hs="$WORK/bin/hsc2hs" \
	--disable-tests --disable-benchmarks exe:darcs \
	> "$WORK/logs/cabal-build.log" 2>&1
then
	fail "cabal build: $(tail -c 1800 "$WORK/logs/cabal-build.log" | tr '\n' ' ')"
fi
bin=$("$CABAL" list-bin --with-compiler="$GHC" --with-hsc2hs="$WORK/bin/hsc2hs" exe:darcs | tr -d '[:space:]')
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
