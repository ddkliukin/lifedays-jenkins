# Jenkins-лабораторія в Docker

Піднімає три машини з завдання як контейнери: Jenkins controller, Jenkins agent і deploy-сервер.
Потрібні тільки Docker і Docker Compose (Ubuntu).

```bash
git clone https://github.com/ddkliukin/lifedays-jenkins.git
cd lifedays-jenkins/jenkins-lab
./setup.sh                      # SSH-ключі, один раз
docker compose up -d --build    # 3-5 хвилин при першому запуску
```

1. Відкрити http://localhost:8080, логін `admin`, пароль `admin`.
2. Job `lifedays` → **Build Now** (перша збірка вручну, далі pollSCM кожні 2 хвилини).
3. Застосунок після деплою: http://localhost:8081 (або http://192.168.56.104).

Зупинити: `docker compose down`. Скинути все: `docker compose down -v`.

Якщо `docker compose up` пише, що мережа 192.168.56.0/24 зайнята, вимкніть host-only мережу VirtualBox або видаліть її.
