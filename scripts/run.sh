#!/usr/bin/env bash
# 컨테이너 기동 + bash 진입 (docker compose 경로).
# 이미 실행 중이면 exec 로 붙는다.
set -euo pipefail
cd "$(dirname "$0")/.."

# .env 없으면 샘플에서 생성
if [ ! -f .env ]; then
    echo "[run.sh] .env 가 없어서 .env.example 에서 생성합니다. 값을 확인/수정 후 다시 실행하세요."
    cp .env.example .env
    exit 1
fi

# 로컬 X 서버에 도커 컨테이너 접속 허용
if command -v xhost >/dev/null 2>&1; then
    xhost +local:root >/dev/null
fi

# 이미 떠 있으면 새 쉘을 붙이고, 아니면 새로 기동
if [ "$(docker ps -q -f name=^/ros1-noetic$)" ]; then
    exec docker exec -it ros1-noetic bash
fi

docker compose up -d
exec docker exec -it ros1-noetic bash
