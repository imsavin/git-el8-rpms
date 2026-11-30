#!/bin/bash
# ============================================================================
#  git packages (version taken from VERSIONS) for RHEL/Rocky 8.
#  Everything builds inside an Apptainer rockylinux:8 container; packaging comes
#  from the stock Rocky 8.10 spec (SPECS/git.spec), see README.md.
#
#  ./build.sh                      # result lands in ~/.bld/out/rpms
#  GIT_RPMS_WORKDIR=/mnt/big ./build.sh
#  WITH_TESTS=1 ./build.sh         # run the git test suite (+~40 min)
#  NO_RUST=1 ./build.sh            # build without the Rust components
#  WITH_INSTAWEB=1 ./build.sh      # also build the git-instaweb subpackage (off by default)
#  SKIP_TEST=1 ./build.sh          # do not run the smoke test inside the image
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
# the path has to be absolute: sudo looks commands up in secure_path and will not
# find an external apptainer (e.g. the one from easybuild) there
AP=$(command -v "${APPTAINER:-apptainer}" 2>/dev/null || true)

hdr() { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
die() { echo "$*" >&2; exit 1; }

# ---------------------------------------------------------------- preconditions
[ -f "$DEF" ] || die "no $DEF — run this from the repository directory"
command -v "$AP" >/dev/null 2>&1 || [ -x "$AP" ] || die "apptainer not found (set APPTAINER=/path/to/apptainer)"
echo "apptainer: $AP"
"$AP" --version

SUDO=
if [ "$(id -u)" -ne 0 ]; then
    SUDO=sudo
    # on most hosts Apptainer cannot mount /proc without root
    sudo -n true 2>/dev/null || die "passwordless sudo is required (or run as root)"
fi

hdr "git $GIT_VERSION, work dir: $WORK"
mkdir -p "$SPEC" "$OUT" "$CACHEDIR"

# ------------------------------------------- rpmbuild inputs, staged in $SPEC
cp "$HERE/SPECS/git.spec" "$SPEC/git.spec"
for f in "$HERE/SOURCES/"*; do cp -a "$f" "$SPEC/"; done

if [ ! -f "$SPEC/$TARBALL" ]; then
    hdr "sources: $TARBALL"
    curl -fL --retry 3 -o "$SPEC/$TARBALL" "$UPSTREAM/$TARBALL"
fi
if [ ! -f "$SPEC/$SIGN" ]; then
    curl -fL --retry 3 -o "$SPEC/$SIGN" "$UPSTREAM/$SIGN"
fi
echo "$SHA256  $SPEC/$TARBALL" | sha256sum -c -

# configuration for %post/%test inside the image
cat > "$SPEC/build.env" <<EOF
GIT_VERSION=$GIT_VERSION
TARBALL=$TARBALL
SHA256=$SHA256
WITH_TESTS=${WITH_TESTS:-0}
NO_RUST=${NO_RUST:-0}
WITH_INSTAWEB=${WITH_INSTAWEB:-0}
EOF

# ------------------------------------------------------------------- the build
# bind only into /mnt: Apptainer requires the target directory to exist in the
# image, and /mnt exists in the base rockylinux. /mnt/spec gets the inputs,
# /mnt/out gets the RPMs.
hdr "apptainer build -> $SIF"
$SUDO APPTAINER_TMPDIR="$WORK" APPTAINER_CACHEDIR="$CACHEDIR" \
    "$AP" build --force ${SKIP_TEST:+-T} --writable-tmpfs \
    --bind "$WORK:/mnt" "$SIF" "$DEF"

# everything coming out of the container is owned by root
$SUDO chown -R "$(id -u):$(id -g)" "$WORK/out" 2>/dev/null || true

hdr "done: $(ls "$OUT"/*.rpm | wc -l) packages in $OUT"
ls -1 "$OUT" | sed 's/^/  /'
echo
rpm -qpi "$OUT"/git-$GIT_VERSION-*.x86_64.rpm | sed -n '1,6p' | sed 's/^/  /'
