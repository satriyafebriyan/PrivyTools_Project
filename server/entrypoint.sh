#!/bin/sh
set -eu

GOTENBERG_PORT=3000
PROXY_PORT="${PORT:-8080}"

# Start Gotenberg bound ONLY to loopback (not exposed publicly),
# with Chromium routes disabled and periodic LibreOffice recycle to conserve RAM on 512 MB plans.
gotenberg \
  --api-bind-ip=127.0.0.1 \
  --api-port="${GOTENBERG_PORT}" \
  --api-timeout=65s \
  --chromium-disable-routes \
  --libreoffice-restart-after=10 &
GOTENBERG_PID=$!

# Start hardened Node.js proxy with a capped V8 heap so LibreOffice keeps RAM headroom.
GOTENBERG_INTERNAL_URL="http://127.0.0.1:${GOTENBERG_PORT}" \
PORT="${PROXY_PORT}" \
node --max-old-space-size=128 /app/server.mjs &
PROXY_PID=$!

shutdown() {
  kill -TERM "${PROXY_PID}" 2>/dev/null || true
  kill -TERM "${GOTENBERG_PID}" 2>/dev/null || true
  wait "${PROXY_PID}" 2>/dev/null || true
  wait "${GOTENBERG_PID}" 2>/dev/null || true
  exit 0
}

trap shutdown INT TERM

# Exit container if either process stops unexpectedly so the platform restarts cleanly.
while kill -0 "${GOTENBERG_PID}" 2>/dev/null && kill -0 "${PROXY_PID}" 2>/dev/null; do
  sleep 2
done

shutdown
