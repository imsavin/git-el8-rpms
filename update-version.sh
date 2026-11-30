#!/bin/bash
# ============================================================================
#  Поднять версию git: ./update-version.sh 2.57.0
#
#  1) скачивает tar.xz и .tar.sign в рабочую папку ($GIT_RPMS_WORKDIR/spec,
#     по умолчанию ~/.bld/spec) и сверяет sha256 по официальным sha256sums.asc;
#  2) правит Version: в SPECS/git.spec и значения в VERSIONS;
#  3) перегенерирует SPECS/changes-from-rocky-8.10.diff.
#
#  Дальше обычная проверка: git diff, ./build.sh
#  Релизы вида 2.57.0.rc1 требуют additionally %{?rcrev} в спеке — не здесь.
# ============================================================================
set -euo pipefail

HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
cd "$HERE"
. ./VERSIONS

V=${1:-}
[ -n "$V" ] || { echo "использование: ./update-version.sh 2.57.0" >&2; exit 1; }
case "$V" in
    [0-9]*.[0-9]*.[0-9]*) ;;
    *) echo "ожидаю версию вида X.Y.Z, получил: $V" >&2; exit 1 ;;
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
[ -n "$SHA" ] || { echo "нет $T в sha256sums.asc — такой версии нет?" >&2; exit 1; }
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
echo "проверьте:  git diff VERSIONS SPECS/git.spec"
echo "собрать:   ./build.sh"
