FROM osrf/ros:noetic-desktop-full

ARG USERNAME=ros
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

# ---- Ubuntu 20.04 EOL (2025-04): archive.ubuntu.com 이 불안정 ----
# 한국 미러(mirror.kakao.com) 로 전환.
RUN printf "deb http://mirror.kakao.com/ubuntu/ focal main restricted universe multiverse\n\
deb http://mirror.kakao.com/ubuntu/ focal-updates main restricted universe multiverse\n" \
      > /etc/apt/sources.list

# ---- 개발 / GUI / 네트워크 도구 설치 ----
RUN apt-get update && apt-get install -y --no-install-recommends \
        sudo git vim nano less tmux curl wget \
        iputils-ping iproute2 net-tools dnsutils \
        build-essential \
        python3-pip python3-catkin-tools python3-tk \
        python3-rosdep python3-rosinstall python3-rosinstall-generator python3-wstool \
        ros-noetic-rqt \
        ros-noetic-rqt-common-plugins \
        ros-noetic-rqt-robot-plugins \
        ros-noetic-rqt-tf-tree \
        ros-noetic-rqt-robot-steering \
        ros-noetic-rqt-multiplot \
        ros-noetic-rqt-graph \
        ros-noetic-rqt-image-view \
        ros-noetic-rviz \
        ros-noetic-tf2-tools \
        ros-noetic-plotjuggler-ros \
        ros-noetic-socketcan-bridge \
        ros-noetic-socketcan-interface \
        ros-noetic-can-msgs \
        can-utils \
        mesa-utils libgl1-mesa-dri libglu1-mesa \
        dbus-x11 \
        libcanberra-gtk-module libcanberra-gtk3-module \
 && rm -rf /var/lib/apt/lists/*

# ---- 호스트와 동일한 UID/GID 를 가진 사용자 생성 ----
RUN if ! getent group ${USER_GID} >/dev/null; then groupadd --gid ${USER_GID} ${USERNAME}; fi \
 && if ! id -u ${USERNAME} >/dev/null 2>&1; then \
      useradd -s /bin/bash --uid ${USER_UID} --gid ${USER_GID} -m ${USERNAME}; \
    fi \
 && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
 && echo 'Defaults env_keep += "DISPLAY XAUTHORITY XDG_RUNTIME_DIR ROS_MASTER_URI ROS_IP ROS_HOSTNAME DBUS_SESSION_BUS_ADDRESS PULSE_SERVER _GROUPS_FIXED"' >> /etc/sudoers.d/${USERNAME} \
 && chmod 0440 /etc/sudoers.d/${USERNAME}

# ---- bashrc: 컬러 프롬프트 + ROS 환경 + alias ----
RUN cat >> /home/${USERNAME}/.bashrc <<'BASHRC'

# ---- prompt / color ----
force_color_prompt=yes
PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
alias ls='ls --color=auto'
alias ll='ls -alhF'
alias la='ls -A'
alias grep='grep --color=auto'
# basic aliases
alias eb='nano ~/.bashrc'
alias sb='source ~/.bashrc'

# ---- ROS 환경 source ----
source /opt/ros/noetic/setup.bash
[ -f /catkin_ws/devel/setup.bash ] && source /catkin_ws/devel/setup.bash
export ROS_MASTER_URI=${ROS_MASTER_URI:-http://localhost:11311}
[ -n "$ROS_IP" ]       && export ROS_IP
[ -n "$ROS_HOSTNAME" ] && export ROS_HOSTNAME

# ---- 워크스페이스 이동 / 빌드 ----
alias cw='cd /catkin_ws'
alias cs='cd /catkin_ws/src'
alias cm='cd /catkin_ws && catkin_make'
alias cst='source /catkin_ws/devel/setup.bash'
alias sros='source /opt/ros/noetic/setup.bash'

# ---- 빌드 산출물 / 로그 청소 ----
alias rosclean_log='rosclean purge -y'
alias rmbuild='rm -rf /catkin_ws/build /catkin_ws/devel /catkin_ws/logs /catkin_ws/install'

# ---- 현재 ROS 네트워크 설정 확인 ----
rosenv() {
    echo "ROS_MASTER_URI = ${ROS_MASTER_URI:-unset}"
    echo "ROS_IP         = ${ROS_IP:-unset}"
    echo "ROS_HOSTNAME   = ${ROS_HOSTNAME:-unset}"
    echo "ROS_PACKAGE_PATH = ${ROS_PACKAGE_PATH:-unset}"
}

BASHRC

USER ${USERNAME}
WORKDIR /catkin_ws

COPY --chown=${USER_UID}:${USER_GID} scripts/entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
CMD ["bash"]
