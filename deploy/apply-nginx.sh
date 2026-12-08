#!/usr/bin/env bash
# nginx 설정을 현재 상태에 맞게 적용한다. (HTTP / HTTPS 자동 판단)
#  - ~/hanex_data/domain 이 없으면      → HTTP 전용 (기존 동작, nginx-hanex.conf 그대로)
#  - 도메인은 있는데 인증서가 아직 없으면 → 임시 HTTP + ACME 챌린지 (발급 직전 상태)
#  - 도메인 + 인증서 둘 다 있으면        → 80→443 리다이렉트 + 443 SSL (정식 HTTPS)
# update.sh / setup-https.sh / setup-lightsail.sh 가 공통으로 호출한다.
set -e

DIR="$HOME/hanex_tool"
DATA_DIR="$HOME/hanex_data"
DOMAIN_FILE="$DATA_DIR/domain"
AVAIL=/etc/nginx/sites-available/hanex
ROOT="$DIR"

DOMAIN=""
[ -f "$DOMAIN_FILE" ] && DOMAIN="$(tr -d ' \t\r\n' < "$DOMAIN_FILE")"
CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"

# 공통 블록 (nginx 변수는 그대로 두기 위해 따옴표 heredoc 사용)
static_block() {
cat <<'EOF'
    location / { try_files $uri $uri/ =404; }
    location ~* \.html$ { add_header Cache-Control "no-cache"; }
    location ~* \.(js|css|png|jpg|svg|ico)$ { expires 7d; add_header Cache-Control "public"; }
EOF
}
api_block() {
cat <<'EOF'
    location /api/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_connect_timeout 10s;
        proxy_send_timeout 200s;
        proxy_read_timeout 200s;
    }
EOF
}
ssl_block() {
cat <<'EOF'
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers off;
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384:ECDHE-ECDSA-CHACHA20-POLY1305:ECDHE-RSA-CHACHA20-POLY1305;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 1d;
EOF
}

if [ -z "$DOMAIN" ]; then
  echo "[nginx] 도메인 없음 → HTTP 전용"
  sudo cp "$DIR/deploy/nginx-hanex.conf" "$AVAIL"

elif ! sudo test -f "$CERT"; then   # live 폴더는 root 전용이라 sudo로 확인
  echo "[nginx] 도메인($DOMAIN) 있음 · 인증서 없음 → 임시 HTTP(ACME 챌린지)"
  sudo tee "$AVAIL" >/dev/null <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN www.$DOMAIN;
    root $ROOT;
    index index.html;

    location /.well-known/acme-challenge/ { root $ROOT; default_type "text/plain"; allow all; }
$(static_block)
$(api_block)
}
EOF

else
  echo "[nginx] 도메인($DOMAIN) + 인증서 → 정식 HTTPS"
  sudo tee "$AVAIL" >/dev/null <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name $DOMAIN www.$DOMAIN;
    location /.well-known/acme-challenge/ { root $ROOT; default_type "text/plain"; allow all; }
    location / { return 301 https://$DOMAIN\$request_uri; }
}
server {
    listen 443 ssl http2;
    listen [::]:443 ssl http2;
    server_name $DOMAIN www.$DOMAIN;
    root $ROOT;
    index index.html;

    ssl_certificate /etc/letsencrypt/live/$DOMAIN/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/$DOMAIN/privkey.pem;
$(ssl_block)
$(static_block)
$(api_block)
}
EOF
fi

sudo ln -sf "$AVAIL" /etc/nginx/sites-enabled/hanex
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl reload nginx
echo "[nginx] 적용 완료"
