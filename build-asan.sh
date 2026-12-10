#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 vX.Y.Z" >&2
  echo "Example: $0 v0.9.15" >&2
  echo "Builds: 148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:vX.Y.Z-asan" >&2
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

VERSION="$1"
if [[ ! "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Invalid version '$VERSION'. Use the form v0.9.15 (without '-asan')." >&2
  usage
  exit 2
fi

BUILD_CPUS="${BUILD_CPUS:-2}"
if [[ ! "$BUILD_CPUS" =~ ^[1-9][0-9]*$ ]]; then
  echo "BUILD_CPUS must be a positive integer; got '$BUILD_CPUS'." >&2
  exit 2
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:${VERSION}-asan"

command -v docker >/dev/null 2>&1 || { echo "docker is required." >&2; exit 1; }
command -v git >/dev/null 2>&1 || { echo "git is required." >&2; exit 1; }
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
  echo "$ROOT is not a Git checkout." >&2
  exit 1
}

# The Dockerfile builds this checkout, not a ref selected by the version label.
git -C "$ROOT" submodule update --init --recursive
SOURCE_COMMIT="$(git -C "$ROOT" rev-parse --short=12 HEAD)"

cat <<EOF
Building ASan image
  source checkout: $ROOT
  source commit:   $SOURCE_COMMIT
  binary version:  ${VERSION}-asan
  image:           $IMAGE
  build cpus:      $BUILD_CPUS
EOF

docker buildx build \
  --load \
  --progress=plain \
  --build-arg BUILD_CPUS="$BUILD_CPUS" \
  --build-arg DRACHTIO_VERSION="${VERSION}-asan" \
  -f "$ROOT/Dockerfile.asan" \
  -t "$IMAGE" \
  "$ROOT"

docker image inspect "$IMAGE" --format 'Built image ID: {{.Id}}'
echo "ASan image ready: $IMAGE"
echo "Run it with: $ROOT/run_asan.sh ${VERSION}-asan"
echo "Optional push: docker push $IMAGE"
