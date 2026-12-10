#!/bin/bash
set -e
# Ключ хоста (щоб агент міг перевірити його через known_hosts) і ключ для входу deploy
cp /keys/deploy_host_ed25519_key /etc/ssh/ssh_host_ed25519_key
cp /keys/deploy_host_ed25519_key.pub /etc/ssh/ssh_host_ed25519_key.pub
chmod 600 /etc/ssh/ssh_host_ed25519_key
mkdir -p /home/deploy/.ssh
cp /keys/deploy_key.pub /home/deploy/.ssh/authorized_keys
chown -R deploy:deploy /home/deploy/.ssh
chmod 700 /home/deploy/.ssh && chmod 600 /home/deploy/.ssh/authorized_keys
nginx
# після перезапуску контейнера піднімаємо останній реліз, якщо він є
[[ -e /opt/lifedays/current ]] && /usr/bin/systemctl start lifedays.service || true
exec /usr/sbin/sshd -D -e -o HostKey=/etc/ssh/ssh_host_ed25519_key
