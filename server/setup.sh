#!/bin/bash
# Сервер обновлений «Касса». Запускать от root. Повторный запуск безопасен.
# Что делает:
#  - заводит пользователя deploy, в папку которого CI кладёт новые APK;
#  - создаёт постоянный тестовый ключ подписи (лежит только на сервере);
#  - запускает простую раздачу файлов на порту 8088 (папка /home/deploy/updates);
#  - готовит одну строку-секрет для GitHub: /root/kassa-deploy.txt
set -e
HP=8088
U=deploy
D=/home/$U

need() { command -v "$1" >/dev/null || { apt-get update -qq && apt-get install -y -qq "$2"; }; }
need python3 python3
need openssl openssl

if ss -ltn | grep -q ":$HP " && ! systemctl is-active -q kassa-updates; then
  echo "Порт $HP уже занят другой программой. Пришлите это сообщение Claude."; exit 1
fi

id "$U" >/dev/null 2>&1 || useradd -m -s /bin/bash "$U"
mkdir -p "$D/updates" "$D/keystore" "$D/.ssh"

[ -f /root/kassa-ci-key ] || ssh-keygen -q -t ed25519 -N '' -C kassa-ci -f /root/kassa-ci-key
grep -qF "$(cat /root/kassa-ci-key.pub)" "$D/.ssh/authorized_keys" 2>/dev/null || cat /root/kassa-ci-key.pub >> "$D/.ssh/authorized_keys"

if [ ! -f "$D/keystore/test.p12" ]; then
  P=$(openssl rand -hex 16); printf %s "$P" > "$D/keystore/pass"
  T=$(mktemp -d)
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/k.pem" -out "$T/c.pem" -days 9000 -subj "/CN=Kassa test/O=Kassa" 2>/dev/null
  openssl pkcs12 -export -inkey "$T/k.pem" -in "$T/c.pem" -name kassa -out "$D/keystore/test.p12" -passout "pass:$P"
  rm -rf "$T"
fi

[ -f "$D/updates/version.json" ] || echo '{"build":0}' > "$D/updates/version.json"
chown -R "$U:$U" "$D"
chmod 700 "$D/.ssh" "$D/keystore"; chmod 600 "$D/.ssh/authorized_keys" "$D"/keystore/*

cat > /etc/systemd/system/kassa-updates.service <<EOF
[Unit]
Description=Kassa updates
After=network.target
[Service]
User=$U
ExecStart=/usr/bin/env python3 -m http.server $HP --directory $D/updates
Restart=always
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable kassa-updates >/dev/null 2>&1
systemctl restart kassa-updates

if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then ufw allow "$HP/tcp" >/dev/null; fi

IP=$(curl -4 -s --max-time 5 https://api.ipify.org || true)
[ -n "$IP" ] || IP=$(hostname -I | awk '{print $1}')
SP=$(sshd -T 2>/dev/null | awk '/^port /{print $2; exit}'); SP=${SP:-22}
HK=$(awk '{print $1" "$2}' /etc/ssh/ssh_host_ed25519_key.pub)
if [ "$SP" = 22 ]; then KH="$IP $HK"; else KH="[$IP]:$SP $HK"; fi
printf '%s\n%s\n%s\n%s\n' "$IP" "$SP" "$KH" "$(cat /root/kassa-ci-key)" | base64 -w0 > /root/kassa-deploy.txt
chmod 600 /root/kassa-deploy.txt

AU=$(sshd -T 2>/dev/null | awk '/^allowusers /{$1="";print}')
if [ -n "$AU" ] && ! echo " $AU " | grep -q " $U "; then
  echo "ВНИМАНИЕ: в настройках SSH разрешены только: $AU. Пришлите это сообщение Claude."
fi
sleep 1
if systemctl is-active -q kassa-updates; then echo "ГОТОВО: сервер обновлений работает, порт $HP."; else echo "ОШИБКА: раздача не запустилась. Пришлите это сообщение Claude."; fi
