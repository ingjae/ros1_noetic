# ROS1 Noetic Docker — SocketCAN + 원격 로봇 GUI 워크스테이션

이 노트북(Ubuntu 24.04)에서 **ROS1 Noetic** 컨테이너를 띄워 두 가지 모드로 사용:

- **로컬 모드** — 컨테이너 안에서 `roscore` 를 직접 돌리고, 호스트의 **SocketCAN** 인터페이스에 연결하여 ROS 노드 실행
- **원격 모드** — 로봇(ROS master: `192.168.34.202:11311`)에 붙어 **RViz / rqt / plotjuggler** 를 GUI 로 확인

Ubuntu 24.04 에는 Noetic 패키지가 없기 때문에 Docker 로 격리된 20.04 환경을 사용한다.
`--network host` + X11 소켓 공유 + `cap_add: NET_ADMIN` 으로 ROS1 통신 · GUI · SocketCAN 을 모두 커버.

---

## 1. 구성

```
ros1_noetic/
├── Dockerfile                 # osrf/ros:noetic-desktop-full 기반, SocketCAN/GUI/개발도구 추가
├── docker-compose.yml         # host network + X11 + CAN + 볼륨 마운트
├── .env.example               # 네트워크/UID 설정 샘플 (로컬/원격 모드 전환)
├── catkin_ws/                 # 호스트와 공유되는 워크스페이스 (컨테이너의 /catkin_ws)
│   └── src/
└── scripts/
    ├── build.sh               # 이미지 빌드
    ├── run.sh                 # 컨테이너 기동 + bash 진입 (compose 사용)
    ├── exec.sh                # 이미 뜬 컨테이너에 새 쉘 하나 더 열기
    ├── stop.sh                # 컨테이너 내리기
    ├── run_nocompose.sh       # compose 없이 docker run 으로 실행
    ├── entrypoint.sh          # 컨테이너 내부 환경 source
    └── check_network.sh       # 로봇 네트워크/마스터 포트 도달성 점검
```

핵심 선택 사항:

| 항목 | 선택 | 이유 |
|------|------|------|
| 베이스 이미지 | `osrf/ros:noetic-desktop-full` | RViz, rqt, tf 등 기본 포함 |
| 네트워크 | `--network host` | ROS1 임의 포트 + SocketCAN(AF_CAN) 모두 host net 필요 |
| CAN | `cap_add: NET_ADMIN` | 컨테이너에서 `ip link set can0 up` 등 CAN 인터페이스 제어 |
| GUI | X11 소켓 + `DISPLAY` + `xhost +local:root` | X11 세션에서 바로 동작 |
| GPU | `/dev/dri` 바인드 | Intel/AMD iGPU 가속. NVIDIA 는 `--gpus all` 로 대체 |
| 사용자 | 호스트와 동일한 UID/GID | 바인드 마운트한 `catkin_ws` 가 root 소유 방지 |
| `shm_size: 1gb` | `/dev/shm` 확장 | Chromium/NW.js 기반 GUI (flexbe_app 등) 가 기본 64MB 에서 멈춤 |
| Audio | `/run/user/<UID>/pulse` 마운트 + `PULSE_SERVER` | PulseAudio/PipeWire-pulse 호스트 소켓 공유로 컨테이너 안에서도 소리 재생 |
| DBus | `dbus-x11` 설치 + 세션 자동 기동 | Chromium 계열의 `StartServiceByName` 블로킹 제거 |
| GPU 그룹 | entrypoint 런타임 GID 동기화 | 호스트 `video/render` GID 가 컨테이너와 다를 때 `/dev/dri` 접근 복구 |

---

## 2. 사전 준비

1. **Docker** 와 `docker compose` 가 설치되어 있고 현재 계정이 `docker` 그룹에 속할 것.
   ```bash
   docker --version
   docker compose version
   groups | grep docker
   ```
2. **X11 세션** 에서 실행 중일 것 (`echo $XDG_SESSION_TYPE` 가 `x11`).
   Wayland 라면 GDM 로그인 화면에서 톱니바퀴 → "Ubuntu on Xorg" 선택.
3. (원격 모드일 때) **노트북이 로봇 네트워크에 접속되어 있을 것.**
4. (로컬 모드일 때) **호스트에 SocketCAN 인터페이스가 설정되어 있을 것.**

---

## 3. 최초 셋업

```bash
cd ~/work/ros1_noetic

# (1) 환경변수 파일 생성 → 모드에 맞게 수정
cp .env.example .env
$EDITOR .env

# (2) 이미지 빌드 (최초 1회, Dockerfile 바뀔 때마다 다시)
./scripts/build.sh
```

---

## 4. 실행

```bash
# 컨테이너 띄우고 bash 진입
./scripts/run.sh

# 다른 터미널에서 같은 컨테이너에 또 붙고 싶다면
./scripts/exec.sh

# 끝났을 때 내리기
./scripts/stop.sh
```

---

## 5. SocketCAN (로컬 모드)

### 5-1. 호스트에서 CAN 인터페이스 올리기

USB-CAN 어댑터(예: PEAK, Canable, Kvaser) 를 꽂으면 `can0` 이 생긴다.

```bash
# 호스트에서 실행
sudo ip link set can0 type can bitrate 500000      # 통신 속도는 로봇에 맞추기
sudo ip link set can0 up
ip -details link show can0

# 잘 떴는지 확인 (CAN 프레임이 흐르면 화면에 찍힘)
candump can0
```

> `--network host` 이므로 호스트에서 올린 `can0` 이 **컨테이너 안에서도 그대로 보인다.**
> 컨테이너에 `NET_ADMIN` 이 있으므로 컨테이너 안에서 직접 `ip link set` 해도 된다.

### 5-2. vcan (가상 CAN) 으로 테스트하기

하드웨어 없이 SocketCAN 경로를 시험할 때:

```bash
# 호스트 또는 컨테이너 안에서
sudo modprobe vcan                                  # 커널 모듈 로드 (호스트에서)
sudo ip link add dev vcan0 type vcan
sudo ip link set vcan0 up

# 터미널 A
candump vcan0

# 터미널 B
cansend vcan0 123#DEADBEEF
```

### 5-3. 컨테이너 안에서 roscore + socketcan_bridge 실행

```bash
# 터미널 1 — roscore (로컬 모드이므로 직접 띄운다)
roscore

# 터미널 2 — socketcan_bridge: can0 ↔ /sent_messages, /received_messages 토픽
rosrun socketcan_bridge socketcan_bridge_node _can_device:=can0

# 터미널 3 — CAN 프레임 확인
rostopic echo /received_messages

# 터미널 4 — CAN 프레임 전송
rostopic pub /sent_messages can_msgs/Frame \
  "{header: {stamp: now}, id: 0x123, is_rtr: false, is_extended: false, is_error: false, dlc: 4, data: [0xDE, 0xAD, 0xBE, 0xEF, 0, 0, 0, 0]}" -1
```

### 5-4. socketcan_bridge 토픽 구조

| 토픽 | 방향 | 설명 |
|------|------|------|
| `/received_messages` | CAN → ROS | CAN 버스에서 들어온 프레임 (`can_msgs/Frame`) |
| `/sent_messages` | ROS → CAN | 이 토픽에 publish 하면 CAN 버스로 전송 |

`can_msgs/Frame` 메시지:
```
std_msgs/Header header
uint32 id
bool   is_rtr
bool   is_extended
bool   is_error
uint8  dlc
uint8[8] data
```

### 5-5. CAN 패키지 정리

| 패키지 | 설명 |
|--------|------|
| `can-utils` | 호스트/컨테이너 CLI 도구 (`candump`, `cansend`, `cangen`, `cansniffer`) |
| `ros-noetic-socketcan-bridge` | SocketCAN ↔ ROS 토픽 브리지 (`socketcan_bridge_node`, `socketcan_to_topic_node`, `topic_to_socketcan_node`) |
| `ros-noetic-socketcan-interface` | `ros_canopen` 스택의 SocketCAN 드라이버 |
| `ros-noetic-can-msgs` | `can_msgs/Frame` 메시지 정의 |

---

## 6. 원격 로봇에 접속해서 GUI 띄우기

`.env` 를 원격 모드로 전환:

```ini
ROS_MASTER_URI=http://192.168.34.202:11311
ROS_IP=192.168.34.XXX          # ← 로봇 서브넷에서 이 노트북의 IP
```

컨테이너 재시작 후:

```bash
# 환경 확인 — 진입 메시지에 ROS_MASTER_URI / ROS_IP 가 찍혔는지 먼저 본다.
rostopic list
rviz
rqt

# 자주 쓰는 것들:
rqt_graph
rosrun rqt_tf_tree rqt_tf_tree
rosrun rqt_image_view rqt_image_view
plotjuggler
```

> `ROS_IP` 가 잘못되면 **로봇 → 내 노트북 방향의 TCP 연결이 실패**해서
> RViz 에 토픽 이름은 보이는데 데이터가 안 들어오는 전형적인 증상이 나온다.

---

## 7. bashrc 내장 alias / 함수

컨테이너 진입 시 자동으로 source 되는 `.bashrc` 에 ROS1 작업용 단축이 들어있다.

| 명령 | 하는 일 |
|------|--------|
| `ll` / `la` | `ls -alhF` / `ls -A` |
| `cw` | `cd /catkin_ws` |
| `cs` | `cd /catkin_ws/src` |
| `cm` | `cd /catkin_ws && catkin_make` |
| `cst` | `source /catkin_ws/devel/setup.bash` (워크스페이스 빌드 후 현재 쉘에 반영) |
| `sros` | `source /opt/ros/noetic/setup.bash` |
| `rosclean_log` | `rosclean purge -y` — `~/.ros/log` 비우기 |
| `rmbuild` | `/catkin_ws/{build,devel,logs,install}` 전부 삭제 (clean build) |
| `rosenv` | 현재 `ROS_MASTER_URI` / `ROS_IP` / `ROS_HOSTNAME` / `ROS_PACKAGE_PATH` 요약 출력 |

> 새 alias 를 추가하려면 `Dockerfile` 의 bashrc heredoc 블록에 한 줄 추가 후 `./scripts/build.sh` 로 재빌드.

---

## 8. 워크스페이스 빌드 (커스텀 메시지 / 노드)

로봇이 자체 msg/srv 를 쓰거나, CAN 위에 자체 노드를 올릴 때:

```bash
# 컨테이너 안에서
cd /catkin_ws/src
git clone <your_package_repo>
cd /catkin_ws
catkin build
source devel/setup.bash
```

`catkin_ws/` 는 호스트와 바인드 마운트 → 컨테이너를 내려도 소스 유지.

---

## 9. 네트워크 점검 (원격 모드)

```bash
./scripts/check_network.sh
```

- `ping 192.168.34.202` → reply 필요. 안 되면 로봇 네트워크 미접속.
- `nc -vz 192.168.34.202 11311` → open 필요. 안 되면 roscore 안 뜬 것.
- 내 IP 중 `192.168.34.x` 인터페이스 확인 → 그 IP를 `ROS_IP` 에.

---

## 10. 트러블슈팅

### SocketCAN 관련

**컨테이너에서 `can0` 이 안 보인다**
- `--network host` 확인. `docker compose` 를 안 쓰고 직접 `docker run` 했다면 `--network host --cap-add NET_ADMIN` 빠뜨렸는지 확인.
- 호스트에서 `ip link show can0` 이 뜨는지 먼저 확인 — USB 어댑터가 인식 안 됐을 수 있다.

**`socketcan_bridge_node` 가 `Failed to open CAN device` 에러**
- `ip link set can0 up` 이 안 됐거나 bitrate 가 미설정.
  ```bash
  sudo ip link set can0 type can bitrate 500000
  sudo ip link set can0 up
  ```
- `can0` 이 error-passive / bus-off 상태: `ip -details -statistics link show can0` 으로 확인 후 `sudo ip link set can0 down && sudo ip link set can0 up` 으로 리셋.

**`modprobe vcan` 이 `not found` 에러**
- `vcan` 커널 모듈은 호스트에서만 로드 가능 (컨테이너는 호스트 커널을 공유).
  ```bash
  # 호스트에서
  sudo modprobe vcan
  ```

### GUI 관련

**"cannot connect to X server :0"**
- `xhost +local:root` 실행 확인. `run.sh` 가 대신 해준다.
- Wayland 세션이면 X 소켓 없음 → X11 세션으로 로그인.

**RViz 화면이 새까맣고 fixed frame 경고**
- `ROS_IP` 오류 가능성 높음. 로봇에서 우리쪽으로 ping 확인 (양방향).

**`rostopic list` → `Unable to contact master`**
- `ROS_MASTER_URI` 확인. 로컬 모드인데 `roscore` 를 안 띄웠거나, 원격 모드인데 IP/포트가 틀린 경우.

**빌드 결과가 호스트에서 root 소유**
- `.env` 의 `USER_UID/USER_GID` 가 호스트 계정과 맞는지 확인 → `./scripts/build.sh --no-cache`.

**NVIDIA GPU**
- `docker-compose.yml` 에서 `devices:` 제거 후 `runtime: nvidia` + `NVIDIA_VISIBLE_DEVICES=all` 추가.

**rqt "No plugins loaded"**
- `rm -rf ~/.config/ros.org/rqt_gui.ini` 로 초기화.

**flexbe_app / 기타 Electron·NW.js 앱이 창은 뜨는데 멈춘다**
- `shm_size: "1gb"` 이 적용됐는지 확인 (`docker inspect ros1-noetic | grep ShmSize`). 기본 64MB 로는 Chromium IPC 가 고갈돼 멈춘다.
- entrypoint 진입 배너의 `DRI groups` 가 비어있지 않은지 확인. 비었다면 `/dev/dri` 바인드가 빠진 것.
- `DBUS session` 주소가 `unset` 이면 `dbus-x11` 미설치.

**libGL/MESA error: `failed to open /dev/dri/card1: Permission denied`**
- 호스트 `video`/`render` GID 와 컨테이너 GID 가 달라서 발생. 이미지 재빌드 후 컨테이너 재기동하면 entrypoint 가 자동으로 그룹을 맞춰준다.
- 배너의 `DRI groups` 줄에 `dri_<숫자>` 형태로 추가돼 있어야 정상.

**MESA: `Driver does not support the 0x7d45 PCI ID`**
- iGPU 가 너무 최신이라 Ubuntu 20.04 의 mesa 드라이버가 인식 못함. 소프트웨어 렌더링으로 fall-back 되므로 기능상 문제는 없음. 무시.

**컨테이너에서 소리가 안 난다**
- 호스트 `/run/user/$UID/pulse/native` 소켓이 존재하는지 확인. 없으면 호스트가 PipeWire 만 쓰는 중 → `pipewire-pulse` 패키지 설치 필요.

---

## 11. 참고: ROS 네트워크 / SocketCAN 요약

**ROS1 네트워크** — 모든 노드가 세 가지를 공유해야 한다:
1. 같은 `ROS_MASTER_URI`
2. 자기 주소(`ROS_IP` 또는 `ROS_HOSTNAME`) — 다른 노드가 역방향 TCP 연결에 사용
3. 양방향 TCP 연결성

→ host network 모드가 사실상 유일하게 안 깨지는 조합.

**SocketCAN** — 리눅스 커널의 CAN 프로토콜 구현. CAN 인터페이스를 일반 네트워크 인터페이스처럼 `ip link` 로 관리한다.
`--network host` 에서 컨테이너는 호스트의 모든 네트워크 인터페이스를 공유하므로, CAN 인터페이스도 추가 설정 없이 보인다.
`cap_add: NET_ADMIN` 은 컨테이너 안에서 CAN 인터페이스를 up/down/설정하기 위해 필요하다.
