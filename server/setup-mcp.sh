#!/bin/bash
# Установка коннектора Vault для Claude на сервер (запускать от root, один раз).
# Служба vault-mcp: https на 8446, только чтение, тот же сертификат Let's Encrypt, что у страницы «Скачать».
# Nextcloud и kassa-api не трогает.
set -u
D=/home/deploy
DATA=$D/kassa-data
PORT=8446
ok() { echo "OK   $*"; }
no() { echo "НЕТ  $*"; echo "ИТОГ: НЕТ"; exit 1; }

[ "$(id -u)" = 0 ] || no "нужен root"
[ -f $D/api/vault_mcp.py ] && ok "файл коннектора на месте" || no "нет $D/api/vault_mcp.py (сначала сборка 35)"

# Сертификат: как у страницы «Скачать» (служба vault-web), иначе из /etc/letsencrypt.
CERT=""; KEY=""
for f in $(systemctl cat vault-web 2>/dev/null | grep -o '/[^ "]*\.pem' | sort -u); do
  case "$f" in *fullchain*|*cert*) [ -z "$CERT" ] && CERT=$f;; *privkey*|*key*) [ -z "$KEY" ] && KEY=$f;; esac
done
if [ -z "$CERT" ] || [ ! -f "$CERT" ]; then
  L=$(ls -d /etc/letsencrypt/live/*/ 2>/dev/null | grep -v README | head -1)
  CERT=${L}fullchain.pem; KEY=${L}privkey.pem
fi
[ -f "$CERT" ] && [ -f "$KEY" ] && ok "сертификат найден" || no "сертификат не найден"
HOST=$(openssl x509 -in "$CERT" -noout -subject | sed 's/.*CN *= *//')
[ -n "$HOST" ] && ok "адрес $HOST" || no "не прочитан адрес из сертификата"

# Копия сертификата для службы (она работает от deploy) и ежедневное обновление копии.
mkdir -p $DATA/mcp-tls $DATA/mcp-state
cat > /usr/local/bin/vault-mcp-cert <<EOF
#!/bin/sh
cmp -s "$CERT" $DATA/mcp-tls/cert.pem || { cp -fL "$CERT" $DATA/mcp-tls/cert.pem; cp -fL "$KEY" $DATA/mcp-tls/key.pem; }
chown -R deploy:deploy $DATA/mcp-tls; chmod 600 $DATA/mcp-tls/key.pem
EOF
chmod 755 /usr/local/bin/vault-mcp-cert && /usr/local/bin/vault-mcp-cert && ok "копия сертификата"
cat > /etc/systemd/system/vault-mcp-cert.service <<EOF
[Unit]
Description=Vault MCP: обновить копию сертификата
[Service]
Type=oneshot
ExecStart=/usr/local/bin/vault-mcp-cert
EOF
cat > /etc/systemd/system/vault-mcp-cert.timer <<EOF
[Unit]
Description=Vault MCP: сертификат раз в день
[Timer]
OnCalendar=daily
Persistent=true
[Install]
WantedBy=timers.target
EOF

# Секрет в адресе: создаётся один раз.
if [ ! -s $DATA/mcp-token ]; then
  python3 -c "import secrets;print(secrets.token_urlsafe(32))" > $DATA/mcp-token
fi
URL="https://$HOST:$PORT/mcp/$(cat $DATA/mcp-token)"
echo "$URL" > $DATA/mcp-url
chown deploy:deploy $DATA/mcp-token $DATA/mcp-url $DATA/mcp-state
chmod 600 $DATA/mcp-token $DATA/mcp-url
ok "ссылка готова"

# Журнал kassa-api читать без root.
usermod -aG systemd-journal deploy 2>/dev/null

cat > /etc/systemd/system/vault-mcp.service <<EOF
[Unit]
Description=Vault MCP (коннектор для Claude, только чтение)
After=network-online.target
[Service]
User=deploy
SupplementaryGroups=systemd-journal
Environment=KASSA_DATA=$DATA
Environment=MCP_PORT=$PORT
Environment=MCP_CERT=$DATA/mcp-tls/cert.pem
Environment=MCP_KEY=$DATA/mcp-tls/key.pem
ExecStart=/usr/bin/env python3 $D/api/vault_mcp.py serve
Restart=always
RestartSec=3
NoNewPrivileges=true
PrivateTmp=true
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now vault-mcp-cert.timer >/dev/null 2>&1
systemctl enable vault-mcp >/dev/null 2>&1
systemctl restart vault-mcp
if command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then ufw allow $PORT/tcp >/dev/null && ok "порт $PORT открыт"; fi
sleep 2
systemctl is-active -q vault-mcp && ok "служба vault-mcp работает" || { journalctl -u vault-mcp -n 15 --no-pager; no "служба не запустилась"; }
R=$(curl -s -m 10 -X POST "$URL" -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}')
echo "$R" | grep -q vault_summary && ok "коннектор отвечает по https" || no "нет ответа по https: $R"
C=$(curl -s -m 10 -o /dev/null -w '%{http_code}' -X POST "https://$HOST:$PORT/mcp/x" -d '{}')
[ "$C" = 404 ] && ok "без секрета — закрыто" || no "без секрета ответ $C"
echo "ИТОГ: OK"
echo "ССЫЛКА ДЛЯ CLAUDE:"
echo "$URL"
