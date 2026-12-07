#!/bin/sh
# Supervises the two Antseed processes in one container: the buyer (which talks
# to the network and holds the wallets) and the gateway (API keys + console,
# which proxies to the buyer). Neither knows about a systemd unit here, so this
# is the supervisor: buyer first, then the gateway in the foreground with its
# signals forwarded by tini.
set -eu

: "${ANTSEED_BUYER_PORT:=8377}"
: "${ANTSEED_GATEWAY_HOST:=0.0.0.0}"
: "${ANTSEED_GATEWAY_PORT:=8379}"
export HOME="${HOME:-/var/lib/antseed}"
mkdir -p "$HOME"

BUYER_PID=""
shutdown() {
  # The gateway drains requests in flight; the buyer follows it down.
  [ -n "$BUYER_PID" ] && kill -TERM "$BUYER_PID" 2>/dev/null || true
  exit 0
}
trap shutdown TERM INT

echo "antseed-entrypoint: starting buyer on port $ANTSEED_BUYER_PORT"
antseed buyer start --port "$ANTSEED_BUYER_PORT" &
BUYER_PID=$!

# Wait for the buyer to accept connections before handing the gateway to it,
# so /v1/models answers as soon as the gateway is up instead of 502-ing.
i=0
while [ "$i" -lt 60 ]; do
  if node -e "const s=require('net').connect($ANTSEED_BUYER_PORT,'127.0.0.1');s.on('connect',()=>{s.destroy();process.exit(0)});s.on('error',()=>process.exit(1))" >/dev/null 2>&1; then
    echo "antseed-entrypoint: buyer is accepting connections"
    break
  fi
  if ! kill -0 "$BUYER_PID" 2>/dev/null; then
    echo "antseed-entrypoint: buyer exited before accepting connections" >&2
    exit 1
  fi
  i=$((i + 1))
  sleep 1
done

# The buyer opens its proxy socket before its control endpoints answer, and on
# a fresh volume it is also installing plugins. The gateway asks the buyer on
# this port whether it applies routing policies; too early, it warns and refuses
# keys that restrict sellers. Give the buyer a moment to settle first.
sleep "${ANTSEED_BUYER_SETTLE_SECONDS:-5}"

set -- gateway start --no-buyer \
  --host "$ANTSEED_GATEWAY_HOST" --port "$ANTSEED_GATEWAY_PORT" \
  --buyer-port "$ANTSEED_BUYER_PORT"
if [ -n "${ANTSEED_GATEWAY_PUBLIC_URL:-}" ]; then
  set -- "$@" --public-url "$ANTSEED_GATEWAY_PUBLIC_URL"
fi

echo "antseed-entrypoint: starting gateway on $ANTSEED_GATEWAY_HOST:$ANTSEED_GATEWAY_PORT"
exec antseed "$@"
