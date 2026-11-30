#!/bin/bash
# ============================================================================
#  Пакеты git (версия из файла VERSIONS) для RHEL/Rocky 8.
#  Сборка идёт внутри Apptainer-контейнера rockylinux:8, пакетообразование —
#  из родного spec Rocky 8.10 (SPECS/git.spec), см. README.md.
#
#  ./build.sh                      # результат в ~/.bld/out/rpms
#  GIT_RPMS_WORKDIR=/mnt/big ./build.sh
#  WITH_TESTS=1 ./build.sh         # гонять тестовый набор git (+~40 мин)
#  NO_RUST=1 ./build.sh            # собрать без rust-компонентов
#  WITH_INSTAWEB=1 ./build.sh      # собрать и подпакет git-instaweb (не по умолчанию)
#  SKIP_TEST=1 ./build.sh          # не запускать смоук-тест внутри образа
# ============================================================================
set -euo pipefail

HERE=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
. "$HERE/VERSIONS"

WORK=${GIT_RPMS_WORKDIR:-$HOME/.bld}
SPEC=$WORK/spec
OUT=$WORK/out/rpms
CACHEDIR=$WORK/cache
SIF=$WORK/rocky8-git.sif
DEF=$HERE/container/rocky8.def
# путь обязан быть абсолютным: sudo ищет команды в secure_path и внешний
# apptainer (например из easybuild) в нём не найдёт
AP=$(command -v "${APPTAINER:-apptainer}" 2>/dev/null || true)

hdr() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { echo "$*" >&2; exit 1; }

# ---------------------------------------------------------------- предусловия
[ -f "$DEF" ] || die "нет $DEF — запускайте из каталога репозитория"
command -v "$AP" >/dev/null 2>&1 || [ -x "$AP" ] || die "apptainer не найден (укажите APPTAINER=/путь/к/apptainer)"
echo "apptainer: $AP"
"$AP" --version

SUDO=
if [ "$(id -u)" -ne 0 ]; then
    SUDO=sudo
    # на большинстве хостов Apptainer без root не может смонтировать /proc
    sudo -n true 2>/dev/null || die "нужен sudo без пароля (или запустите от root)"
fi

hdr "git $GIT_VERSION, рабочая папка: $WORK"
mkdir -p "$SPEC" "$OUT" "$CACHEDIR"

# ------------------------------------------------- входы для rpmbuild в $SPEC
cp "$HERE/SPECS/git.spec" "$SPEC/git.spec"
for f in "$HERE/SOURCES/"*; do cp -a "$f" "$SPEC/"; done

if [ ! -f "$SPEC/$TARBALL" ]; then
    hdr "исходники: $TARBALL"
    curl -fL --retry 3 -o "$SPEC/$TARBALL" "$UPSTREAM/$TARBALL"
fi
if [ ! -f "$SPEC/$SIGN" ]; then
    curl -fL --retry 3 -o "$SPEC/$SIGN" "$UPSTREAM/$SIGN"
fi
echo "$SHA256  $SPEC/$TARBALL" | sha256sum -c -

# конфигурация для %post/%test внутри образа
cat > "$SPEC/build.env" <<EOF
GIT_VERSION=$GIT_VERSION
TARBALL=$TARBALL
SHA256=$SHA256
WITH_TESTS=${WITH_TESTS:-0}
NO_RUST=${NO_RUST:-0}
WITH_INSTAWEB=${WITH_INSTAWEB:-0}
EOF

# ------------------------------------------------------------------- сборка
# bind только в /mnt: Apptainer требует, чтобы каталог назначения существовал
# в образе, /mnt есть в базовом rockylinux. В /mnt/spec — входы, /mnt/out — RPM.
hdr "apptainer build -> $SIF"
$SUDO APPTAINER_TMPDIR="$WORK" APPTAINER_CACHEDIR="$CACHEDIR" \
    "$AP" build --force ${SKIP_TEST:+-T} --writable-tmpfs \
    --bind "$WORK:/mnt" "$SIF" "$DEF"

# из контейнера всё приходит от root
$SUDO chown -R "$(id -u):$(id -g)" "$WORK/out" 2>/dev/null || true

hdr "готово: $(ls "$OUT"/*.rpm | wc -l) пакетов в $OUT"
ls -1 "$OUT" | sed 's/^/  /'
echo
rpm -qpi "$OUT"/git-$GIT_VERSION-*.x86_64.rpm | sed -n '1,6p' | sed 's/^/  /'
