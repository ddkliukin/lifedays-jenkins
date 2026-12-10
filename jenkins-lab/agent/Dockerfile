FROM jenkins/ssh-agent:jdk21
RUN apt-get update && apt-get install -y --no-install-recommends \
      python3 python3-venv git curl openssh-client \
    && rm -rf /var/lib/apt/lists/*
COPY entrypoint.sh /usr/local/bin/agent-entrypoint.sh
RUN chmod +x /usr/local/bin/agent-entrypoint.sh
ENTRYPOINT ["/usr/local/bin/agent-entrypoint.sh"]
