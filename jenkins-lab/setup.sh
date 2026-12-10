#!/usr/bin/env bash
# Генерує SSH-ключі для лабораторії (один раз перед docker compose up).
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p keys
[[ -f keys/agent_key ]]  || ssh-keygen -q -t ed25519 -N "" -C "jenkins-controller->agent" -f keys/agent_key
[[ -f keys/deploy_key ]] || ssh-keygen -q -t ed25519 -N "" -C "jenkins-deploy" -f keys/deploy_key
[[ -f keys/deploy_host_ed25519_key ]] || ssh-keygen -q -t ed25519 -N "" -C "vm4-deploy-host" -f keys/deploy_host_ed25519_key
echo "192.168.56.104 $(cut -d' ' -f1,2 keys/deploy_host_ed25519_key.pub)" > keys/known_hosts
chmod 755 keys && chmod 644 keys/*
echo "AGENT_PUBKEY=$(cat keys/agent_key.pub)" > .env
echo "Ключі готові. Далі: docker compose up -d --build"
