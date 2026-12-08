#!/usr/bin/env bash
# 코드 갱신: GitHub 최신 pull 후 nginx 리로드
set -e
DIR="$HOME/hanex_tool"
git -C "$DIR" pull
chmod -R a+rX "$DIR"
# 가온 중계 서버 설정 최신화 + 재시작 (있을 때만)
if [ -f /etc/systemd/system/gaon-proxy.service ]; then
  sudo cp "$DIR/deploy/gaon-proxy.service" /etc/systemd/system/gaon-proxy.service
  sudo systemctl daemon-reload
  sudo systemctl restart gaon-proxy
fi
# nginx 설정 적용 (HTTP/HTTPS 자동 판단 · 도메인 설정 시 HTTPS 유지)
bash "$DIR/deploy/apply-nginx.sh"
echo "갱신 완료 ($(git -C "$DIR" rev-parse --short HEAD))"
