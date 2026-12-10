# Звіт: Jenkins. Базовий CI/CD пайплайн

**Дисципліна:** ДІВ 2 «DevOps і хмарні обчислення», гр. k.503
**Студент:** Клюкін Денис Денисович
**Викладач:** Узун Д. Д.

## 1. Мета

Встановити та налаштувати Jenkins і реалізувати базовий пайплайн з трьома ролями:
Jenkins-диспетчер (controller), Jenkins-агент та деплоймент-сервер. Застосунок — навчальний
Flask-проєкт **LifeDays** (рахує кількість днів від дати народження).

## 2. Архітектура

| Роль | ВМ | IP (host-only мережа VirtualBox) | Що встановлено |
|---|---|---|---|
| Jenkins controller | vm1-jenkins | 192.168.56.101 | Ubuntu 24.04, OpenJDK 21, Jenkins LTS |
| Jenkins agent | vm2-agent | 192.168.56.102 | Ubuntu 24.04, OpenJDK 21, Python 3.12, git, curl |
| Deploy server | vm4-deploy | 192.168.56.104 | Ubuntu 24.04, Python 3.12, Nginx, systemd-сервіс `lifedays` |

Схема роботи:

```
GitHub (main) ──pollSCM кожні 2 хв──► Jenkins controller ──SSH──► Agent [linux-python]
                                                                   │ checkout → venv → pytest → tar.gz
                                                                   └──scp + ssh deploy.sh──► Deploy server
                                                                                             gunicorn :8000 ← nginx :80
```

Етапи пайплайну (`Jenkinsfile`): **Checkout → Dependencies → Tests → Package → Deploy → Smoke test**.

## 3. Покрокова реалізація

### Крок 1. Підготовка ВМ
Створено три ВМ Ubuntu Server 24.04 у VirtualBox з адаптерами NAT (інтернет) + Host-only (`192.168.56.0/24`), задано статичні IP через netplan.

```bash
sudo apt update && sudo apt -y upgrade
sudo hostnamectl set-hostname vm1-jenkins   # vm2-agent / vm4-deploy відповідно
```

![Три ВМ у VirtualBox](screenshots/01-vms.png)

### Крок 2. Встановлення Jenkins на controller (vm1)
```bash
sudo apt install -y fontconfig openjdk-21-jre
sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
  | sudo tee /etc/apt/sources.list.d/jenkins.list
sudo apt update && sudo apt install -y jenkins
sudo systemctl enable --now jenkins
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```
Відкрито `http://192.168.56.101:8080`, введено початковий пароль, встановлено рекомендовані плагіни
та додатково **SSH Build Agents**, **SSH Agent**, **JUnit**, **Pipeline**, **Git**. Створено адміністратора.
Кількість виконавців на вбудованому вузлі встановлено в 0 — збірки йдуть лише на агенті.

![Jenkins після встановлення](screenshots/02-jenkins-unlock.png)
![Встановлені плагіни](screenshots/03-plugins.png)

### Крок 3. Налаштування агента (vm2)
```bash
sudo apt install -y openjdk-21-jre-headless python3 python3-venv git curl
sudo useradd -m -s /bin/bash jenkins
sudo mkdir -p /home/jenkins/agent && sudo chown jenkins: /home/jenkins/agent
```
На controller згенеровано ключ для підключення до агента, публічну частину додано в
`/home/jenkins/.ssh/authorized_keys` на vm2:
```bash
sudo -u jenkins ssh-keygen -t ed25519 -f /var/lib/jenkins/.ssh/agent_key -N ""
```
У Jenkins: *Manage Jenkins → Credentials* — додано `agent-ssh` (SSH Username with private key, user `jenkins`).
*Manage Jenkins → Nodes → New node*: `vm2-agent`, Permanent Agent, Remote root `/home/jenkins/agent`,
**Labels: `linux-python`**, Launch method: *Launch agents via SSH*, Host `192.168.56.102`, Credentials `agent-ssh`.

![Агент онлайн](screenshots/04-agent-online.png)

### Крок 4. Налаштування деплоймент-сервера (vm4)
```bash
sudo apt install -y python3 python3-venv nginx curl
sudo useradd -m -s /bin/bash deploy
sudo mkdir -p /opt/lifedays/{incoming,releases} && sudo chown -R deploy: /opt/lifedays
# systemd-сервіс і nginx з каталогу config/ репозиторію
sudo cp config/lifedays.service /etc/systemd/system/
sudo cp config/nginx.conf /etc/nginx/sites-available/lifedays
sudo ln -sf /etc/nginx/sites-available/lifedays /etc/nginx/sites-enabled/default
sudo systemctl daemon-reload && sudo systemctl enable lifedays && sudo systemctl reload nginx
# deploy може лише перезапускати сервіс
echo 'deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart lifedays.service' | sudo tee /etc/sudoers.d/deploy
```
На агенті ключ для деплою (`ssh-keygen -t ed25519 -f deploy_key`), публічну частину додано в
`/home/deploy/.ssh/authorized_keys` на vm4, приватну — в Jenkins як credential **`deploy-ssh`** (user `deploy`).
Ключ хоста vm4 додано в `~jenkins/.ssh/known_hosts` на агенті (`ssh-keyscan 192.168.56.104`).

![Credentials у Jenkins](screenshots/05-credentials.png)

### Крок 5. Репозиторій GitHub
Код проєкту з архіву `lifedays.zip` завантажено в репозиторій GitHub (гілка `main`).
Для доступу Jenkins до репозиторію додано deploy key / credential GitHub SSH.

![Репозиторій на GitHub](screenshots/06-github-repo.png)

### Крок 6. Створення пайплайну
*New Item → Pipeline* `lifedays`, *Pipeline script from SCM*, Git, URL репозиторію, гілка `*/main`,
Script Path `Jenkinsfile`. Перша збірка запущена вручну, далі тригер `pollSCM('H/2 * * * *')` перевіряє
репозиторій кожні дві хвилини.

Ключові частини `Jenkinsfile`:
- `agent { label 'linux-python' }` — збірка виконується на агенті vm2;
- `Tests` — `pytest` з публікацією результатів через `junit 'results.xml'`;
- `Package` — архів `dist/lifedays.tar.gz` зберігається як артефакт збірки;
- `Deploy` — `sshagent(['deploy-ssh'])`, `scp` архіву та запуск `scripts/deploy.sh` на vm4
  (новий реліз у `/opt/lifedays/releases/<BUILD_NUMBER>`, атомарне перемикання симлінку `current`,
  перевірка `/health` і автоматичний відкат до попереднього релізу при помилці);
- `Smoke test` — `curl` до `http://192.168.56.104/health` і головної сторінки.

![Налаштування job](screenshots/07-job-config.png)

### Крок 7. Результат збірки
![Stage View — усі етапи зелені](screenshots/08-stage-view.png)
![Результати тестів (11 passed)](screenshots/09-test-results.png)
![Артефакт lifedays.tar.gz](screenshots/10-artifact.png)

### Крок 8. Перевірка деплою
```bash
curl http://192.168.56.104/health
# {"status":"ok","version":"1.0.0"}
```
![Застосунок LifeDays у браузері](screenshots/11-app.png)

### Крок 9. Перевірка CI при новому коміті
Змінено `VERSION` на `1.0.1` і зроблено push у `main` — протягом двох хвилин Jenkins автоматично
запустив нову збірку, після деплою `/health` повертає нову версію.

![Автоматична збірка після push](screenshots/12-auto-build.png)

## 4. Висновок
Встановлено Jenkins і налаштовано розподілену схему controller → agent → deploy server.
Реалізовано декларативний пайплайн, який автоматично забирає код з GitHub, встановлює залежності,
запускає тести, пакує артефакт, розгортає його на сервері через SSH з відкатом при збої та перевіряє
доступність застосунку. Секрети (SSH-ключі) зберігаються лише в Jenkins Credentials і не потрапляють у репозиторій.
