#!/usr/bin/env bash
# 최초 1회: 무료 HTTPS(Let's Encrypt) 설정 + 자동 갱신
#
# 사용법 (서버에서):
#   bash ~/hanex_tool/deploy/setup-https.sh                 # 도메인 없이: <고정IP>.sslip.io 주소로 HTTPS
#   bash ~/hanex_tool/deploy/setup-https.sh <도메인> [이메일]  # 회사 도메인이 생기면 (DNS A레코드 → 고정IP 먼저)
#
# sslip.io: 43-202-224-2.sslip.io 처럼 IP가 들어간 이름이 그 IP를 가리키는 무료 DNS. 구매·설정 필요 없음.
set -e

DIR="$HOME/hanex_tool"
DATA_DIR="$HOME/hanex_data"
mkdir -p "$DATA_DIR"

DOMAIN="${1:-}"
EMAIL="${2:-}"
if [ -z "$DOMAIN" ]; then
  IP="$(curl -fsS http://checkip.amazonaws.com | tr -d ' \r\n')"
  [ -n "$IP" ] || { echo "공인 IP를 알 수 없습니다. 도메인을 직접 넣어 주세요."; exit 1; }
  DOMAIN="$(echo "$IP" | tr . -).sslip.io"
fi
if [ -n "$EMAIL" ]; then MAIL_OPT=(-m "$EMAIL"); else MAIL_OPT=(--register-unsafely-without-email); fi

echo "[1/5] certbot 설치"
sudo apt-get update </dev/null
sudo apt-get install -y certbot </dev/null

echo "[2/5] 도메인 기록: $DOMAIN"
echo "$DOMAIN" > "$DATA_DIR/domain"

echo "[3/5] 임시 HTTP 설정 적용 (인증 챌린지용)"
bash "$DIR/deploy/apply-nginx.sh"

echo "[4/5] 인증서 발급 (webroot)"
CB=(sudo certbot certonly --webroot -w "$DIR" --agree-tos "${MAIL_OPT[@]}" --non-interactive --keep-until-expiring --deploy-hook "systemctl reload nginx")
case "$DOMAIN" in
  *.sslip.io) "${CB[@]}" -d "$DOMAIN" ;;
  *)  # www 포함해서 시도 → www DNS가 없으면 도메인 단독으로 재시도
      if ! "${CB[@]}" -d "$DOMAIN" -d "www.$DOMAIN"; then
        echo "  · www 포함 발급 실패 → 도메인 단독으로 재시도"
        "${CB[@]}" -d "$DOMAIN"
      fi ;;
esac

echo "[5/5] 정식 HTTPS 설정 적용"
bash "$DIR/deploy/apply-nginx.sh"

echo ""
echo "완료! 새 주소: https://$DOMAIN/"
echo "(예전 http:// 주소로 들어오면 자동으로 이 주소로 넘어갑니다)"
echo "자동 갱신은 certbot 타이머가 처리합니다. (수동 확인: sudo certbot renew --dry-run)"
