#!/usr/bin/env bash
# 도커 이미지 빌드. .env 의 UID/GID 를 반영.
set -euo pipefail
cd "$(dirname "$0")/.."

docker compose build "$@"
