#!/bin/bash
# Сервер учёта «Касса» на 611x. Запускать от root. Повторный запуск безопасен.
# Nextcloud (/opt/nc) не трогает. Код сервера потом выкладывает CI.
set -e
U=deploy
D=/home/$U
N=611x.l.time4vps.cloud

id "$U" >/dev/null 2>&1 || { echo "НЕТ: сначала нужен kassa-setup.sh"; exit 1; }
command -v python3 >/dev/null || { apt-get update -qq && apt-get install -y -qq python3; }
command -v openssl >/dev/null || { apt-get update -qq && apt-get install -y -qq openssl; }
# Порт: прежний, если уже выбран; иначе первый свободный из списка.
P=$(cat "$D/kassa-data/port" 2>/dev/null || true)
if [ -z "$P" ]; then
  for x in 8444 9443 10443 18443 28443; do
    if ! ss -ltn | grep -q ":$x "; then P=$x; break; fi
  done
fi
[ -n "$P" ] || { echo "НЕТ: не нашёл свободный порт"; exit 1; }

mkdir -p "$D/api" "$D/kassa-data/tls" "$D/kassa-data/backup"
if [ ! -f "$D/kassa-data/tls/cert.pem" ]; then
  IP=$(curl -4 -s --max-time 5 https://api.ipify.org || true)
  [ -n "$IP" ] || IP=$(hostname -I | awk '{print $1}')
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$D/kassa-data/tls/key.pem" -out "$D/kassa-data/tls/cert.pem" \
    -subj "/CN=$N" -addext "subjectAltName=DNS:$N,IP:$IP" 2>/dev/null
fi
echo "$P" > "$D/kassa-data/port"
chown -R "$U:$U" "$D/api" "$D/kassa-data"
chmod 700 "$D/kassa-data" "$D/kassa-data/tls"
chmod 600 "$D/kassa-data/tls/key.pem"

cat > /etc/systemd/system/kassa-api.service <<EOF
[Unit]
Description=Kassa API
After=network.target
[Service]
User=$U
WorkingDirectory=$D
Environment=KASSA_DATA=$D/kassa-data
Environment=KASSA_PORT=$P
ExecStart=/usr/bin/env python3 $D/api/kassa_api.py serve
Restart=always
RestartSec=10
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable kassa-api >/dev/null 2>&1
systemctl restart kassa-api || true

echo "45 3 * * * $U KASSA_DATA=$D/kassa-data /usr/bin/env python3 $D/api/kassa_api.py backup >/dev/null 2>&1" > /etc/cron.d/kassa-backup
chmod 644 /etc/cron.d/kassa-backup

if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then ufw allow "$P/tcp" >/dev/null; fi

[ -f "$D/kassa-data/tls/cert.pem" ] && systemctl is-enabled -q kassa-api && echo "OK: сервер учёта подготовлен, порт $P" || echo "НЕТ: что-то не настроилось"
