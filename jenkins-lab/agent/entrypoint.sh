#!/bin/bash
# Довіряємо ключу хоста deploy-сервера, далі стандартний запуск sshd агента.
set -e
mkdir -p /home/jenkins/.ssh
cp /keys/known_hosts /home/jenkins/.ssh/known_hosts
chown -R jenkins:jenkins /home/jenkins/.ssh
chmod 700 /home/jenkins/.ssh
chmod 644 /home/jenkins/.ssh/known_hosts
exec setup-sshd "$@"
