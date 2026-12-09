%global debug_package %{nil}
%global _find_debuginfo_opts --no-ar-files
Summary:	Darcs revision control system
Name:		darcs
Version:	2.18.6
Release:	4
License:	GPL-2.0-or-later
Group:		Development/Other
URL:		https://darcs.net/
# Built with the ghc package (GHC 9.14.2) and cabal-install 3.18.2.0.
# Hackage is vendored. ghc and cabal-install exist only on x86_64 and znver1.
ExclusiveArch:	x86_64 znver1
Source0:	darcs-%{version}.tar.gz
Source1:	darcs-%{version}-ghc914-hackage.tar.gz
Source2:	darcs-%{version}.cabal.project.freeze
Source3:	darcs-build.sh
# Released cborg 0.2.10.0 and serialise 0.2.6.1 with base < 4.23 and
# containers < 0.9, matching upstream master. tls needs both.
Source4:	darcs-%{version}-ghc914-local.tar.gz

BuildRequires:	ghc >= 9.14.2
BuildRequires:	cabal-install = 3.18.2.0
# The ghc package requires gcc, gcc-c++, lld, gmp, and numa.
BuildRequires:	pkgconfig(zlib)
BuildRequires:	pkgconfig(ncurses)
BuildRequires:	python
BuildRequires:	file
BuildRequires:	tar
BuildRequires:	gzip
BuildRequires:	findutils
BuildRequires:	coreutils
BuildRequires:	diffutils
BuildRequires:	sed
BuildRequires:	gawk
BuildRequires:	grep

%description
Darcs is a distributed, interactive revision control system. This
build is 2.18.6, compiled by the ghc package (GHC 9.14.2) and
cabal-install 3.18.2.0. Dependencies are a vendored Hackage cache.
The build does not use the network: proxies point at a closed local
port, and cabal is not passed --offline because that flag rejects
vendored tarballs (Cabal issue 7125). The package ships the darcs
executable. It does not ship the Haskell library.

%prep
	set -eu
	cd %{_builddir}
	rm -rf darcs-root
	mkdir -p darcs-root/incoming
	cp -a %{SOURCE0} darcs-root/incoming/darcs-%{version}.tar.gz
	cp -a %{SOURCE1} darcs-root/incoming/darcs-%{version}-ghc914-hackage.tar.gz
	cp -a %{SOURCE2} darcs-root/incoming/darcs-%{version}.cabal.project.freeze
	cp -a %{SOURCE3} darcs-root/incoming/darcs-build.sh
	cp -a %{SOURCE4} darcs-root/incoming/darcs-%{version}-ghc914-local.tar.gz
	chmod 755 darcs-root/incoming/darcs-build.sh
	set +u

%build
	set -eu
	bash %{_builddir}/darcs-root/incoming/darcs-build.sh \
		"%{_builddir}/darcs-root"
	set +u

%install
	set -eu
	mkdir -p %{buildroot}%{_bindir}
	mkdir -p %{buildroot}%{_mandir}/man1
	mkdir -p %{buildroot}%{_datadir}/bash-completion/completions
	mkdir -p %{buildroot}%{_datadir}/zsh/site-functions
	mkdir -p %{buildroot}%{_docdir}/darcs
	install -m 755 %{_builddir}/darcs-root/dest/bin/darcs \
		%{buildroot}%{_bindir}/darcs
	install -m 644 %{_builddir}/darcs-root/dest/share/man/man1/darcs.1 \
		%{buildroot}%{_mandir}/man1/darcs.1
	install -m 644 %{_builddir}/darcs-root/dest/share/bash-completion/completions/darcs \
		%{buildroot}%{_datadir}/bash-completion/completions/darcs
	install -m 644 %{_builddir}/darcs-root/dest/share/zsh/site-functions/_darcs \
		%{buildroot}%{_datadir}/zsh/site-functions/_darcs
	cp -a %{_builddir}/darcs-root/dest/share/doc/darcs/. \
		%{buildroot}%{_docdir}/darcs/
	set +u

%files
%{_bindir}/darcs
%{_mandir}/man1/darcs.1*
%{_datadir}/bash-completion/completions/darcs
%{_datadir}/zsh/site-functions/_darcs
%{_docdir}/darcs

%check
	set -eu
	b=%{buildroot}%{_bindir}/darcs
	export TMPDIR=%{_builddir}/darcs-root/work/tmp
	export TEMP=$TMPDIR
	export TMP=$TMPDIR
	mkdir -p "$TMPDIR" check
	export http_proxy=http://127.0.0.1:9
	export https_proxy=http://127.0.0.1:9
	export HTTP_PROXY=http://127.0.0.1:9
	export HTTPS_PROXY=http://127.0.0.1:9
	export all_proxy=http://127.0.0.1:9
	export ALL_PROXY=http://127.0.0.1:9
	ver=$("$b" --version | awk 'NR==1{print; exit}')
	test "$ver" = "2.18.6 (release)"
	cd check
	"$b" init
	printf 'hello\n' > file.txt
	"$b" add file.txt
	"$b" record -a -m 'add file' --author 'Packager <packager@example.com>'
	"$b" log --last 1 > log.txt
	grep -q 'add file' log.txt
	set +u
