#!/usr/bin/env bash
# 호스트에서 로봇 네트워크 상태를 빠르게 점검.
# 컨테이너 밖에서 먼저 확인한 뒤, 같은 결과가 컨테이너 안에서도 나오는지 비교.
set -u
cd "$(dirname "$0")/.."

MASTER_URI_DEFAULT="http://192.168.34.202:11311"

if [ -f .env ]; then
    set -a; . ./.env; set +a
fi
MASTER_URI="${ROS_MASTER_URI:-$MASTER_URI_DEFAULT}"

# URI → host:port 파싱
host_port="${MASTER_URI#*//}"
host="${host_port%%:*}"
port="${host_port##*:}"
port="${port%%/*}"

echo "== 로봇 마스터: $host:$port =="
echo
echo "[1] 라우팅 테이블"
ip route
echo
echo "[2] 로봇 쪽 IP 도달 테스트 (ping 3회)"
ping -c 3 -W 1 "$host" || echo "  -> ping 실패: 로봇 네트워크에 아직 연결되지 않았을 가능성"
echo
echo "[3] ROS master TCP 포트 도달성"
if command -v nc >/dev/null 2>&1; then
    nc -vz -w 2 "$host" "$port" || echo "  -> 포트 $port 닫힘/차단: 로봇에서 roscore 가 뜨지 않았거나 방화벽"
else
    (exec 3<>/dev/tcp/"$host"/"$port") 2>/dev/null && echo "  OK: $host:$port 연결됨" || echo "  -> $host:$port 연결 실패"
fi
echo
echo "[4] 이 노트북이 로봇 서브넷에서 가진 IP (ROS_IP 로 사용)"
ip -4 -o addr show | awk '{print "  "$2" "$4}'
