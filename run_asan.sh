#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: $0 vX.Y.Z-asan" >&2
  echo "Example: $0 v0.9.15-asan" >&2
  echo "Optional environment: EXTERNAL_IP=<ip> LOCAL_SIP_IP=<ip> ASAN_OPTIONS=<options>" >&2
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

VERSION="$1"
if [[ ! "$VERSION" =~ ^v[0-9]+\.[0-9]+\.[0-9]+-asan$ ]]; then
  echo "Invalid version '$VERSION'. Use the form v0.9.15-asan." >&2
  usage
  exit 2
fi

IMAGE="148700657535.dkr.ecr.us-west-2.amazonaws.com/drachtio/drachtio-server-fixed:${VERSION}"
ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:abort_on_error=1:symbolize=1:fast_unwind_on_fatal=0}"

command -v docker >/dev/null 2>&1 || { echo "docker is required." >&2; exit 1; }
docker image inspect "$IMAGE" >/dev/null 2>&1 || {
  echo "Image is not available locally: $IMAGE" >&2
  echo "Build it with ./build-asan.sh ${VERSION%-asan}, or pull it first." >&2
  exit 1
}

EXTERNAL_IP="${EXTERNAL_IP:-}"
if [[ -z "$EXTERNAL_IP" ]]; then
  EXTERNAL_IP="$(curl --connect-timeout 2 -s http://169.254.169.254/latest/meta-data/local-ipv4 || true)"
fi
if [[ -z "$EXTERNAL_IP" ]]; then
  echo "Unable to determine EXTERNAL_IP from instance metadata. Set EXTERNAL_IP explicitly." >&2
  exit 1
fi
LOCAL_SIP_IP="${LOCAL_SIP_IP:-$EXTERNAL_IP}"

echo "Using image: $IMAGE"
echo "Using external IP: $EXTERNAL_IP; SIP contact IP: $LOCAL_SIP_IP"
echo "Using ASAN_OPTIONS: $ASAN_OPTIONS"
echo "Replacing sipengine and sipengine_clv (vib_proxy_app is not changed)."
docker rm -f sipengine sipengine_clv >/dev/null 2>&1 || true

docker run \
  --network host \
  --name sipengine \
  --restart unless-stopped \
  -d \
  -e ASAN_OPTIONS="$ASAN_OPTIONS" \
  "$IMAGE" \
  drachtio \
  --contact "sip:${LOCAL_SIP_IP}:5060;transport=udp" \
  --contact "sip:127.0.0.1:5060;transport=udp" \
  --external-ip "$EXTERNAL_IP" \
  --address 0.0.0.0 \
  --port 5022 \
  --loglevel debug \
  --sofia-loglevel 9 \
  --disable-session-timers

docker run \
  --network host \
  --name sipengine_clv \
  --restart unless-stopped \
  -d \
  -e ASAN_OPTIONS="$ASAN_OPTIONS" \
  "$IMAGE" \
  drachtio \
  --contact "sip:${LOCAL_SIP_IP}:5030;transport=udp" \
  --contact "sip:127.0.0.1:5030;transport=udp" \
  --external-ip "$EXTERNAL_IP" \
  --address 0.0.0.0 \
  --port 5029 \
  --loglevel debug \
  --sofia-loglevel 9 \
  --disable-session-timers

sleep 2
for container in sipengine sipengine_clv; do
  running="$(docker inspect -f '{{.State.Running}}' "$container")"
  if [[ "$running" != "true" ]]; then
    echo "$container failed to start; inspect: docker logs $container" >&2
    exit 1
  fi
done

docker inspect -f '{{.Name}} image={{.Config.Image}} status={{.State.Status}} restarts={{.RestartCount}}' \
  sipengine sipengine_clv
docker logs sipengine 2>&1 | grep -m1 'Starting drachtio version' || true
docker logs sipengine_clv 2>&1 | grep -m1 'Starting drachtio version' || true

echo "ASan sipengines are running. Restart vib separately if your test requires it."
