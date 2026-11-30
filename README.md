# git for RHEL/Rocky 8: fresh upstream releases inside the distribution's packaging logic

The packages are built **from the stock Rocky 8 spec** — the very `git.spec`
that AppStream ships, only with a bumped `Version:`. So the subpackage set,
names, dependencies and file layout match the distribution ones, while the
version is current.

The build lives inside **Apptainer** (`rockylinux:8`); nothing gets installed on
the host.

> This branch (`en`) is an English translation of `main`: comments, messages and
> documentation only — the spec, the sources and the build logic are identical.
> Version bumps happen on `main`, then `en` is rebased onto it.

## Quick start

```sh
curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/en/get.sh | bash
```

or by hand:

```sh
git clone https://github.com/imsavin/git-el8-rpms
cd git-el8-rpms && ./build.sh
```

The built RPMs land in `~/.bld/out/rpms/` (another work dir is fine:
`GIT_RPMS_WORKDIR=/mnt/big ./build.sh`). For the version currently in `VERSIONS`
that is 19 packages (`git-instaweb` only with `WITH_INSTAWEB=1`, see "Build
options"):

```
git git-all git-core git-core-doc git-daemon git-email git-svn gitweb gitk
git-gui git-subtree git-credential-libsecret perl-Git perl-Git-SVN
+ git-debuginfo git-debugsource git-core-debuginfo git-daemon-debuginfo
  git-credential-libsecret-debuginfo
```

On a real Rocky/RHEL 8 this is a regular upgrade of the distribution git:

```sh
dnf upgrade ./*.rpm
```

## Repository

```
VERSIONS                    git version and source sha256 — the single place
                            where the version is set
build.sh                    the build: stages the inputs, calls apptainer, shows the result
get.sh                      "clone and build right away" (curl | bash)
update-version.sh           ./update-version.sh 2.57.0 — bump the version (see below)
container/rocky8.def        Apptainer: dnf builddep from the spec -> rpmbuild -> RPM layout
SPECS/git.spec              Rocky 8.10 spec with a bumped version
SPECS/upstream/…            the original Rocky 8.10 spec (git-2.43.7-1.el8_10), for comparison
SPECS/changes-from-rocky-8.10.diff
                            all of our spec edits as a single diff
SOURCES/                    the files the spec requires (gitweb/git-daemon/
                            git-instaweb configs, systemd units, .gitignore
                            templates, Junio's gpg key)
```

The source tar.xz is not kept in the repository (11 MB): `build.sh` downloads it
from kernel.org itself and verifies the `SHA256` from `VERSIONS`; the spec
additionally checks Junio Hamano's GPG signature (`.tar.sign`).

## A new git version

```sh
./update-version.sh 2.57.0     # updates VERSIONS + Version: in the spec, regenerates the diff
git diff
./build.sh
```

The script checks sha256 against the official `sha256sums.asc`. If upstream moved
something around in the tree (it happened: `contrib/emacs`, `contrib/hg-to-git`,
`*.txt` → `*.adoc`), `rpmbuild` will honestly fail — the fixes go into
`SPECS/git.spec`.

## Build options

| variable | what it does |
|---|---|
| `GIT_RPMS_WORKDIR=/path` | work dir (`~/.bld` by default): the RPMs are written there too |
| `WITH_TESTS=1` | run the git test suite in `%check` (+~40 minutes) |
| `NO_RUST=1` | build without the Rust components (`NO_RUST=YesPlease` for make) |
| `WITH_INSTAWEB=1` | build the `git-instaweb` subpackage (off by default: it pulls in `httpd`) |
| `SKIP_TEST=1` | do not run the smoke test inside the image |
| `APPTAINER=/path` | a different apptainer/singularity binary |

The smoke test (`%test` in the def) installs the resulting packages into the
container and checks `git version`, a commit, `git fsck --strict`, the presence
of `git-subtree`/`git-pack-objects`, the hook templates, `perl -MGit`. It writes
into tmpfs, so the image is not modified, and the same test can be run
separately:

```sh
sudo apptainer test --writable-tmpfs ~/.bld/rocky8-git.sif
```

## What is changed in the distribution spec

The full list is in `SPECS/changes-from-rocky-8.10.diff` (~300 lines, mostly
patch removals). In short, for git 2.56.1:

1. `Version: 2.43.7` → `2.56.1`, patches 0–8 removed (everything is already
   upstream; checked with `patch --dry-run --fuzz=0` against 2.43.7).
2. `BuildRequires: rust cargo` — 2.56.x has some Rust code (`Cargo.toml`,
   `rust-version = 1.49`, no external crates). RHEL8 has rust/cargo 1.97 in
   AppStream; disabled by `NO_RUST=1`.
3. `%check`: there is no `make test` target in newer versions → `DEVELOPER=1
   TEST_END_OF_MIGRATION=required make development test`.
4. The 2.56.x layout: man sources `.txt` → `.adoc`; `contrib/hg-to-git` removed
   (it moved to `git-svn`), `contrib/emacs`, special handling of `contrib/hooks`;
   the man page `gitremote-helpers.1` renamed to `git-gitremote-helper.1`.
5. `%configure`: `NO_TCLTK`/`NO_TKSCR` removed from the common flags (x86_64
   needs tcl/tk for `--tcltk=gpl`), kept only for non-x86_64; for `-debuginfo`
   the debug flags now go to Rust as well (`RUST_DEBUG_FLAGS`).
6. `git-gui`/`gitk`/`gitk-wish`: shebang `#!/usr/bin/tclsh` → `tclsh8.6`
   (RHEL8 has no `/usr/bin/tclsh`).
7. `%preun` for `perl-Git`/`perl-Git-SVN` moved to `%pre`: RPM 4.14 uses
   new-style scripts, and "perl-Git-SVN requires perl-Git = %{EVR}" was
   otherwise violated on removal.
8. `git-instaweb` is an optional subpackage (`%bcond_with instaweb`) and is not
   built by default: it is the only one pulling in `httpd`. With
   `--without instaweb`, `git-instaweb`, its man page and
   `Documentation/*instaweb*` are cleaned out of buildroot and out of the source
   tree (following the cvs/p4 pattern), so they end up neither in `git-core-doc`
   nor in the unpackaged-file list; `git-all` no longer requires them.

## Notes about the host (why it is done this way)

* The build runs under `sudo`: on this kernel Apptainer 1.3.2 cannot mount
  `/proc` without root (`failed to mount proc filesystem: operation not
  permitted` — the child user namespace will not let a fresh procfs be mounted).
* `APPTAINER_TMPDIR`/`APPTAINER_CACHEDIR` point at the work dir instead of
  `/tmp` (there is usually a hundred megabytes in `/tmp`).
* bind — strictly into `/mnt`: Apptainer requires the target directory to exist,
  and `/mnt` is in the base image. `$WORK/spec` arrives as `/mnt/spec`,
  `$WORK/out` as `/mnt/out`.
* The spec pulls its dependencies itself via `dnf builddep`, so the BR list is
  not duplicated in the repository.

## Licenses

`SPECS/git.spec` and `SOURCES/` come from the `git-2.43.7-1.el8_10.src.rpm`
package (Rocky Linux, GPLv2); the repository scripts are MIT-0, use them as your
own.
