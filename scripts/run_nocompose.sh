#!/usr/bin/env bash
# docker compose 를 쓰지 않는 순수 `docker run` 버전.
# compose 가 깔려있지 않거나, 실행 파라미터를 직접 조정하고 싶을 때 참고용.
set -euo pipefail
cd "$(dirname "$0")/.."

# .env 로드 (존재 시)
if [ -f .env ]; then
    set -a; . ./.env; set +a
fi

: "${ROS_MASTER_URI:=http://localhost:11311}"
: "${ROS_IP:=}"
: "${USER_UID:=$(id -u)}"
: "${USER_GID:=$(id -g)}"

IMAGE=ros1-noetic:dev
NAME=ros1-noetic

# 빌드 (최초 1회 혹은 Dockerfile 변경시)
docker build \
    --build-arg USER_UID="${USER_UID}" \
    --build-arg USER_GID="${USER_GID}" \
    -t "${IMAGE}" .

# 이미 떠 있으면 붙기
if [ "$(docker ps -q -f name=^/${NAME}$)" ]; then
    exec docker exec -it "${NAME}" bash
fi

# 죽어있는 동일 이름 컨테이너 제거
docker rm -f "${NAME}" >/dev/null 2>&1 || true

xhost +local:root >/dev/null 2>&1 || true

docker run -it --rm \
    --name "${NAME}" \
    --hostname "${NAME}" \
    --network host \
    --ipc host \
    --pid host \
    --cap-add NET_ADMIN \
    -e DISPLAY="${DISPLAY}" \
    -e QT_X11_NO_MITSHM=1 \
    -e ROS_MASTER_URI="${ROS_MASTER_URI}" \
    -e ROS_IP="${ROS_IP}" \
    -e ROS_HOSTNAME="${ROS_HOSTNAME:-}" \
    -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
    -v "${XAUTHORITY:-$HOME/.Xauthority}":/home/ros/.Xauthority:rw \
    -v "$(pwd)/catkin_ws":/catkin_ws \
    -v /etc/localtime:/etc/localtime:ro \
    --device /dev/dri:/dev/dri \
    "${IMAGE}" bash
