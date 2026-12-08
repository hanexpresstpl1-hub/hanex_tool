#!/usr/bin/env bash
# 자동 갱신: GitHub main 에 새 커밋이 있으면 update.sh 실행 (cron 이 2분마다 호출)
# 최초 1회 설치:  bash ~/hanex_tool/deploy/autopull.sh install
# 로그: ~/hanex_data/autopull.log
set -uo pipefail
export TZ=Asia/Seoul
DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOGDIR="$HOME/hanex_data"
LOG="$LOGDIR/autopull.log"
mkdir -p "$LOGDIR"

if [ "${1:-}" = "install" ]; then
  echo "*/2 * * * * $(whoami) /bin/bash $DIR/deploy/autopull.sh" | sudo tee /etc/cron.d/hanex-autopull >/dev/null
  sudo chmod 644 /etc/cron.d/hanex-autopull
  bash "$DIR/deploy/update.sh"
  echo "자동 갱신 설치 완료: GitHub main 에 올리면 2분 안에 서버가 스스로 갱신합니다 (로그 $LOG)"
  exit 0
fi

exec 9>/tmp/hanex-autopull.lock
flock -n 9 || exit 0
cd "$DIR" || exit 0
git fetch -q origin main 2>>"$LOG" || exit 0
LOCAL="$(git rev-parse HEAD)"
REMOTE="$(git rev-parse origin/main)"
[ "$LOCAL" = "$REMOTE" ] && exit 0
{
  echo "== $(date '+%F %T') 새 커밋 $LOCAL -> $REMOTE"
  bash "$DIR/deploy/update.sh"
} >>"$LOG" 2>&1
# 로그 크기 제한
[ "$(wc -c <"$LOG")" -gt 500000 ] && tail -n 300 "$LOG" >"$LOG.tmp" && mv "$LOG.tmp" "$LOG"
exit 0
