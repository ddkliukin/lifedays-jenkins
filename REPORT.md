# Звіт: Jenkins. Базовий CI/CD пайплайн

**Дисципліна:** ДІВ 2 «DevOps і хмарні обчислення»
**Студент:** Клюкін Денис Денисович
**Викладач:** Узун Д. Д.

## 1. Мета

Встановити та налаштувати Jenkins і реалізувати базовий пайплайн з трьома ролями:
Jenkins-диспетчер (controller), Jenkins-агент та деплоймент-сервер. Застосунок — навчальний
Flask-проєкт **LifeDays** з архіву до завдання (рахує кількість днів від дати народження).

## 2. Архітектура

Замість трьох віртуальних машин використано три Docker-контейнери в окремій мережі
`192.168.56.0/24` з тими самими адресами, що й у матеріалі (`jenkins-lab/docker-compose.yml`).

| Роль | Контейнер | IP | Що всередині |
|---|---|---|---|
| Jenkins controller | vm1-jenkins | 192.168.56.101 | Jenkins LTS (JDK 21), плагіни, конфігурація як код (JCasC) |
| Jenkins agent | vm2-agent | 192.168.56.102 | SSH-агент Jenkins (JDK 21), Python 3, git, curl, label `linux-python` |
| Deploy server | vm4-deploy | 192.168.56.104 | Ubuntu 24.04, sshd, Nginx, Python 3.12, користувач `deploy` |

```
GitHub (main) ──pollSCM кожні 2 хв──► Jenkins controller ──SSH──► Agent [linux-python]
                                                                   │ checkout → venv → pytest → tar.gz
                                                                   └──scp + ssh deploy.sh──► Deploy server
                                                                                             gunicorn :8000 ← nginx :80
```

Етапи пайплайну (`Jenkinsfile`): **Checkout → Dependencies → Tests → Package → Deploy → Smoke test**.

## 3. Покрокова реалізація

### Крок 1. Підготовка оточення
```bash
git clone https://github.com/ddkliukin/lifedays-jenkins.git
cd lifedays-jenkins/jenkins-lab
./setup.sh                      # генерує SSH-ключі: controller→agent, agent→deploy, host key deploy-сервера
docker compose up -d --build
docker compose ps
```
![Три контейнери запущені](screenshots/01-vms.png)

### Крок 2. Встановлення Jenkins (controller)
Образ `jenkins/jenkins:lts-jdk21` (`jenkins-lab/jenkins/Dockerfile`). Майстер першого запуску вимкнено,
адміністратор, агент, credentials і job задаються файлом `jenkins/casc.yaml` (плагін Configuration as Code).
На вбудованому вузлі 0 виконавців — усі збірки йдуть тільки на агенті.

![Jenkins після запуску](screenshots/02-jenkins-unlock.png)

Плагіни (`jenkins/plugins.txt`): Pipeline, Pipeline Stage View, Git, SSH Build Agents, SSH Agent,
SSH Credentials, JUnit, Job DSL, Configuration as Code.

![Встановлені плагіни](screenshots/03-plugins.png)

### Крок 3. Налаштування агента
Образ `jenkins/ssh-agent:jdk21` + Python 3, venv, git, curl (`jenkins-lab/agent/Dockerfile`).
Controller підключається до агента по SSH (credential `agent-ssh`, користувач `jenkins`),
вузол `vm2-agent`, Remote root `/home/jenkins/agent`, **label `linux-python`**.

![Агент онлайн](screenshots/04-agent-online.png)

### Крок 4. Налаштування деплоймент-сервера
`jenkins-lab/deploy/Dockerfile`: Ubuntu 24.04, sshd, Nginx (конфіг `config/nginx.conf`),
користувач `deploy`, каталоги `/opt/lifedays/{incoming,releases}`, sudo тільки на
`systemctl restart lifedays.service`. Оскільки в контейнері немає systemd, команда
`systemctl restart lifedays.service` реалізована невеликим скриптом, що запускає той самий
`gunicorn`, що й `config/lifedays.service`.

Агент заходить на сервер по SSH з ключем `deploy-ssh`; ключ хоста сервера внесено в `known_hosts`
агента, тому перевірка хоста (`BatchMode=yes`) проходить без ручного підтвердження.

![Credentials у Jenkins](screenshots/05-credentials.png)

### Крок 5. Репозиторій GitHub
Код проєкту з архіву `lifedays.zip` завантажено в публічний репозиторій GitHub, гілка `main`.

![Репозиторій на GitHub](screenshots/06-github-repo.png)

### Крок 6. Пайплайн
Job `lifedays` — *Pipeline script from SCM*, Git `https://github.com/ddkliukin/lifedays-jenkins.git`,
гілка `*/main`, `Jenkinsfile`. Перша збірка запускається вручну, далі `pollSCM('H/2 * * * *')`.

- `agent { label 'linux-python' }` — збірка на агенті;
- `Tests` — `pytest` з публікацією результатів через `junit 'results.xml'`;
- `Package` — архів `dist/lifedays.tar.gz` як артефакт збірки;
- `Deploy` — `sshagent(['deploy-ssh'])`, `scp` архіву і запуск `scripts/deploy.sh` на сервері
  (реліз у `/opt/lifedays/releases/<BUILD_NUMBER>`, атомарне перемикання симлінку `current`,
  перевірка `/health`, автоматичний відкат при помилці);
- `Smoke test` — `curl` до `http://192.168.56.104/health` і головної сторінки.

![Налаштування job](screenshots/07-job-config.png)

### Крок 7. Результат збірки
![Stage View](screenshots/08-stage-view.png)
![Результати тестів](screenshots/09-test-results.png)
![Артефакт lifedays.tar.gz](screenshots/10-artifact.png)

### Крок 8. Перевірка деплою
```bash
curl http://192.168.56.104/health
```
![Застосунок LifeDays у браузері](screenshots/11-app.png)

### Крок 9. Автоматична збірка після коміту
Змінено `VERSION` і зроблено push у `main` — Jenkins сам запустив нову збірку (Started by an SCM change),
після деплою `/health` повертає нову версію.

![Автоматична збірка після push](screenshots/12-auto-build.png)

## 4. Висновок
Налаштовано Jenkins у розподіленій схемі controller → agent → deploy server. Реалізовано декларативний
пайплайн, який автоматично бере код з GitHub, встановлює залежності, запускає тести, пакує артефакт,
розгортає його на сервері через SSH з відкатом при збої та перевіряє доступність застосунку.
Секрети (SSH-ключі) генеруються локально, зберігаються в Jenkins Credentials і не потрапляють у репозиторій.
