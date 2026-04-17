FROM osrf/ros:noetic-desktop-full

ARG USERNAME=ros
ARG USER_UID=1000
ARG USER_GID=1000

ENV DEBIAN_FRONTEND=noninteractive
ENV LANG=C.UTF-8

# ---- 개발 / GUI / 네트워크 도구 설치 ----
RUN apt-get update && apt-get install -y --no-install-recommends \
        sudo git vim nano less tmux curl wget \
        iputils-ping iproute2 net-tools dnsutils \
        build-essential \
        python3-pip python3-catkin-tools \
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
 && rm -rf /var/lib/apt/lists/*

# ---- 호스트와 동일한 UID/GID 를 가진 사용자 생성 ----
RUN if ! getent group ${USER_GID} >/dev/null; then groupadd --gid ${USER_GID} ${USERNAME}; fi \
 && if ! id -u ${USERNAME} >/dev/null 2>&1; then \
      useradd -s /bin/bash --uid ${USER_UID} --gid ${USER_GID} -m ${USERNAME}; \
    fi \
 && echo "${USERNAME} ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/${USERNAME} \
 && chmod 0440 /etc/sudoers.d/${USERNAME}

# ---- bashrc 에서 ROS / 워크스페이스 자동 source ----
RUN echo "source /opt/ros/noetic/setup.bash" >> /home/${USERNAME}/.bashrc \
 && echo '[ -f /catkin_ws/devel/setup.bash ] && source /catkin_ws/devel/setup.bash' >> /home/${USERNAME}/.bashrc \
 && echo 'export ROS_MASTER_URI=${ROS_MASTER_URI:-http://localhost:11311}' >> /home/${USERNAME}/.bashrc \
 && echo '[ -n "$ROS_IP" ]       && export ROS_IP'       >> /home/${USERNAME}/.bashrc \
 && echo '[ -n "$ROS_HOSTNAME" ] && export ROS_HOSTNAME' >> /home/${USERNAME}/.bashrc

USER ${USERNAME}
WORKDIR /catkin_ws

COPY --chown=${USER_UID}:${USER_GID} scripts/entrypoint.sh /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
CMD ["bash"]
