#!/usr/bin/env bash
# Deploys the backend to contabo16:/opt/brushloom and (re)starts it.
# Run from the repo root: bash server/deploy.sh
# The server's .env (OPENAI_API_KEY etc.) is created by hand once and never touched here.
set -euo pipefail
HOST=${HOST:-contabo16}
DIR=/opt/brushloom
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/pipeline"
cp -r server/app server/Dockerfile server/docker-compose.yml server/requirements.txt server/brushloom.caddy "$tmp/"
rm -rf "$tmp/app/__pycache__"
cp tool/ai_proto/proto.py tool/ai_proto/rig.py "$tmp/pipeline/"
ssh "$HOST" "mkdir -p $DIR/data && test -f $DIR/.env || { echo 'missing $DIR/.env'; exit 1; }"
tar -C "$tmp" -czf - . | ssh "$HOST" "tar -C $DIR -xzf - && chown -R 10001 $DIR/data"
ssh "$HOST" "cd $DIR && docker compose up -d --build && for i in $(seq 20); do curl -fsS http://127.0.0.1:8097/healthz && exit 0; sleep 1; done; exit 1"
echo
echo "deployed"
