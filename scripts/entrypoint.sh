#!/usr/bin/env bash
set -e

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
