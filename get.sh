#!/bin/bash
# ============================================================================
#  «Склонировать и сразу собрать» — один файл.
#
#   curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/main/get.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/main/get.sh \
#        | bash -s -- /home/avial/src/git-el8-rpms
#
#   bash get.sh                      # клонирует в ./git-el8-rpms и собирает
#   bash get.sh /путь/куда           # клонирует туда и собирает
#
#  Все настройки build.sh передаются окружением:
#   GIT_RPMS_WORKDIR=/mnt/big WITH_TESTS=1 bash get.sh
#
#  Если скрипт запускается из уже склонированного репозитория — клонирование
#  пропускается, сразу собирается.
# ============================================================================
set -euo pipefail

REPO=imsavin/git-el8-rpms
BRANCH=main
TARGET=${1:-git-el8-rpms}
shift || true

SELF=$(readlink -f "$0" 2>/dev/null || echo "$0")
if [ -f "$(dirname "$SELF")/VERSIONS" ]; then
    echo "Каталог уже склонирован: $(dirname "$SELF")"
    exec bash "$(dirname "$SELF")/build.sh" "$@"
fi

if command -v git >/dev/null 2>&1; then
    git clone --depth 1 --branch "$BRANCH" "https://github.com/$REPO.git" "$TARGET"
else
    # git не обязателен: хватает curl
    mkdir -p "$TARGET"
    curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" \
        | tar -xz --strip-components=1 -C "$TARGET"
fi

cd "$(readlink -f "$TARGET")"
echo
echo "Склонирован $REPO ($(git rev-parse --short HEAD 2>/dev/null || echo tarball)) — собираем"
exec bash build.sh "$@"
