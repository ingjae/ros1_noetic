#!/usr/bin/env bash
set -e

# sudo / ROS 의 "unable to resolve host" 해결: 호스트명을 127.0.0.1 에 매핑
if ! grep -q "$(hostname)" /etc/hosts 2>/dev/null; then
    echo "127.0.0.1 $(hostname)" | sudo tee -a /etc/hosts >/dev/null 2>&1 || true
fi

# ---- /dev/dri GPU 그룹 GID 런타임 동기화 ----
# 호스트의 video / render GID 는 배포판마다 다르다 (예: Ubuntu 25 render=992).
# 컨테이너 기본 GID 와 다르면 /dev/dri/* 접근 시 "Permission denied" 가 나고
# Chromium / NW.js (flexbe_app) GPU 프로세스가 무한 재시도하며 UI 가 멈춘다.
# 호스트의 실제 GID 를 읽어 같은 GID 의 그룹을 만들고 user 를 집어넣는다.
# 이미 실행된 프로세스의 supplementary groups 는 usermod 로 갱신되지 않으므로
# sudo 로 자기 자신을 재실행하여 새 그룹 멤버십을 적용한다.
if [ -z "${_GROUPS_FIXED:-}" ] && [ -d /dev/dri ]; then
    need_reexec=0
    for dev in /dev/dri/card* /dev/dri/renderD*; do
        [ -e "$dev" ] || continue
        dev_gid=$(stat -c '%g' "$dev")
        if id -G | tr ' ' '\n' | grep -qx "$dev_gid"; then
            continue
        fi
        gname=$(getent group "$dev_gid" | cut -d: -f1 || true)
        if [ -z "$gname" ]; then
            gname="dri_${dev_gid}"
            sudo groupadd -g "$dev_gid" "$gname" >/dev/null 2>&1 || true
        fi
        sudo usermod -aG "$gname" "$(id -un)" >/dev/null 2>&1 || true
        need_reexec=1
    done
    if [ "$need_reexec" = "1" ]; then
        export _GROUPS_FIXED=1
        exec sudo -E -u "$(id -un)" -- "$0" "$@"
    fi
fi
export _GROUPS_FIXED=1

# compose 가 빈 문자열로 export 한 ROS_IP / ROS_HOSTNAME 는 "unset" 으로 정리
# (ROS 가 빈 값을 "invalid" 로 에러 처리하기 때문)
[ -z "${ROS_IP:-}" ]       && unset ROS_IP
[ -z "${ROS_HOSTNAME:-}" ] && unset ROS_HOSTNAME

# XDG_RUNTIME_DIR 이 없으면 dbus-launch / pulse 가 실패한다. 없으면 만든다.
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 700 "$XDG_RUNTIME_DIR" 2>/dev/null || true
fi

# Chromium / NW.js 계열이 dbus 세션을 못 찾으면 StartServiceByName 호출이 블로킹되며
# 앱이 일시 멈추거나 CPU 를 태운다. 세션 주소 없으면 하나 띄운다.
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-launch >/dev/null 2>&1; then
    eval "$(dbus-launch --sh-syntax 2>/dev/null || true)"
    export DBUS_SESSION_BUS_ADDRESS DBUS_SESSION_BUS_PID
fi

# at-spi accessibility 브리지 (dbus) 경고 차단
export NO_AT_BRIDGE=1

# ROS 환경 + 워크스페이스 source (존재할 때만)
source /opt/ros/noetic/setup.bash
if [ -f /catkin_ws/devel/setup.bash ]; then
    source /catkin_ws/devel/setup.bash
fi

# 진입 시 현재 환경 요약
dri_groups=$(id -Gn | tr ' ' '\n' | grep -E '^(video|render|dri_)' | tr '\n' ' ')
cat <<EOF
-----------------------------------------------------------
  ROS Noetic container
  ROS_MASTER_URI = ${ROS_MASTER_URI:-unset}
  ROS_IP         = ${ROS_IP:-unset}
  ROS_HOSTNAME   = ${ROS_HOSTNAME:-unset}
  DISPLAY        = ${DISPLAY:-unset}
  DRI groups     = ${dri_groups:-none}
  DBUS session   = ${DBUS_SESSION_BUS_ADDRESS:-unset}
-----------------------------------------------------------
EOF

exec "$@"
