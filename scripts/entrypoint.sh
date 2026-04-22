#!/usr/bin/env bash
set -e

# sudo / ROS 의 "unable to resolve host" 해결: 호스트명을 127.0.0.1 에 매핑
if ! grep -q "$(hostname)" /etc/hosts 2>/dev/null; then
    echo "127.0.0.1 $(hostname)" | sudo tee -a /etc/hosts >/dev/null 2>&1 || true
fi

# compose 가 빈 문자열로 export 한 ROS_IP / ROS_HOSTNAME 는 "unset" 으로 정리
# (ROS 가 빈 값을 "invalid" 로 에러 처리하기 때문)
[ -z "${ROS_IP:-}" ]       && unset ROS_IP
[ -z "${ROS_HOSTNAME:-}" ] && unset ROS_HOSTNAME

# ROS 환경 + 워크스페이스 source (존재할 때만)
source /opt/ros/noetic/setup.bash
if [ -f /catkin_ws/devel/setup.bash ]; then
    source /catkin_ws/devel/setup.bash
fi

# 진입 시 현재 네트워크 설정 요약
cat <<EOF
-----------------------------------------------------------
  ROS Noetic container
  ROS_MASTER_URI = ${ROS_MASTER_URI:-unset}
  ROS_IP         = ${ROS_IP:-unset}
  ROS_HOSTNAME   = ${ROS_HOSTNAME:-unset}
-----------------------------------------------------------
EOF

exec "$@"
