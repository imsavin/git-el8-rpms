#!/bin/bash
# ============================================================================
#  "Clone and build right away" — a single file.
#
#   curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/en/get.sh | bash
#   curl -fsSL https://raw.githubusercontent.com/imsavin/git-el8-rpms/en/get.sh \
#        | bash -s -- /home/avial/src/git-el8-rpms
#
#   bash get.sh                      # clones into ./git-el8-rpms and builds
#   bash get.sh /path/to/target      # clones there and builds
#
#  All build.sh settings are passed through the environment:
#   GIT_RPMS_WORKDIR=/mnt/big WITH_TESTS=1 bash get.sh
#
#  If the script is run from an already cloned repository, the clone step is
#  skipped and the build starts straight away.
# ============================================================================
set -euo pipefail

REPO=imsavin/git-el8-rpms
# has to match the branch this copy of the script lives on
BRANCH=${GIT_RPMS_BRANCH:-en}
TARGET=${1:-git-el8-rpms}
shift || true

SELF=$(readlink -f "$0" 2>/dev/null || echo "$0")
if [ -f "$(dirname "$SELF")/VERSIONS" ]; then
    echo "already cloned into: $(dirname "$SELF")"
    exec bash "$(dirname "$SELF")/build.sh" "$@"
fi

if command -v git >/dev/null 2>&1; then
    git clone --depth 1 --branch "$BRANCH" "https://github.com/$REPO.git" "$TARGET"
else
    # git is not required: curl is enough
    mkdir -p "$TARGET"
    curl -fsSL "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" \
        | tar -xz --strip-components=1 -C "$TARGET"
fi

cd "$(readlink -f "$TARGET")"
echo
echo "cloned $REPO ($(git rev-parse --short HEAD 2>/dev/null || echo tarball)) — building"
exec bash build.sh "$@"
