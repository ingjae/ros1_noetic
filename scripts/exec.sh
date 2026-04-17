#!/usr/bin/env bash
# 이미 떠 있는 ros1-noetic 컨테이너에 새 쉘을 하나 더 연다 (여러 터미널 동시 사용).
set -euo pipefail
exec docker exec -it ros1-noetic bash
