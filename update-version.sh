#!/bin/bash
# ============================================================================
#  Bump the git version: ./update-version.sh 2.57.0
#
#  1) downloads tar.xz and .tar.sign into the work dir ($GIT_RPMS_WORKDIR/spec,
#     ~/.bld/spec by default) and checks sha256 against the official
#     sha256sums.asc;
#  2) updates Version: in SPECS/git.spec and the values in VERSIONS;
#  3) regenerates SPECS/changes-from-rocky-8.10.diff.
#
#  The usual check afterwards: git diff, ./build.sh
#  Releases like 2.57.0.rc1 additionally need %{?rcrev} in the spec — not here.
# ============================================================================
set -euo pipefail

HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
cd "$HERE"
. ./VERSIONS

V=${1:-}
[ -n "$V" ] || { echo "usage: ./update-version.sh 2.57.0" >&2; exit 1; }
case "$V" in
    [0-9]*.[0-9]*.[0-9]*) ;;
    *) echo "expected a version like X.Y.Z, got: $V" >&2; exit 1 ;;
esac

BASE=${UPSTREAM:-https://cdn.kernel.org/pub/software/scm/git}
T=git-$V.tar.xz
S=git-$V.tar.sign
SPEC=${GIT_RPMS_WORKDIR:-$HOME/.bld}/spec

echo "==> $T"
mkdir -p "$SPEC"
curl -fL --retry 3 -o "$SPEC/$T" "$BASE/$T"
curl -fL --retry 3 -o "$SPEC/$S" "$BASE/$S"
SHA=$(curl -fsSL "$BASE/sha256sums.asc" | awk -v f="$T" '$2 == f {print $1}')
[ -n "$SHA" ] || { echo "$T is not in sha256sums.asc — no such version?" >&2; exit 1; }
echo "$SHA  $SPEC/$T" | sha256sum -c -

echo "==> Version: $GIT_VERSION -> $V"
sed -i "s|^Version:[[:space:]].*|Version:        $V|" SPECS/git.spec
sed -i "s|^GIT_VERSION=.*|GIT_VERSION=$V|; s|^TARBALL=.*|TARBALL=$T|;
        s|^SIGN=.*|SIGN=$S|; s|^SHA256=.*|SHA256=$SHA|" VERSIONS

diff -u --label a/SPECS/upstream/rocky-8.10-git-2.43.7.spec \
         --label b/SPECS/git.spec \
         SPECS/upstream/rocky-8.10-git-2.43.7.spec SPECS/git.spec \
    > SPECS/changes-from-rocky-8.10.diff

echo
echo "check:     git diff VERSIONS SPECS/git.spec"
echo "build it:  ./build.sh"
