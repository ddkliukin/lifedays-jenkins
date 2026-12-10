FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends \
      openssh-server python3 python3-venv nginx curl sudo procps ca-certificates \
    && rm -rf /var/lib/apt/lists/*
RUN useradd -m -s /bin/bash deploy \
    && mkdir -p /opt/lifedays/incoming /opt/lifedays/releases /run/sshd \
    && chown -R deploy:deploy /opt/lifedays \
    && echo 'deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart lifedays.service' > /etc/sudoers.d/deploy \
    && chmod 440 /etc/sudoers.d/deploy \
    && sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
# nginx-конфіг і unit-файл беремо з репозиторію
COPY config/nginx.conf /etc/nginx/sites-enabled/default
COPY config/lifedays.service /etc/systemd/system/lifedays.service
# У контейнері немає systemd: легкий замінник systemctl для restart lifedays.service
COPY jenkins-lab/deploy/systemctl /usr/bin/systemctl
COPY jenkins-lab/deploy/entrypoint.sh /entrypoint.sh
RUN chmod +x /usr/bin/systemctl /entrypoint.sh
EXPOSE 22 80
ENTRYPOINT ["/entrypoint.sh"]
