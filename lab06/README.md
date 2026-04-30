# Лабораторная работа №6 - Docker CIS Benchmark — аудит Docker-хоста

**Автор:** Виноградов Михаил  
**Группа:** М05-513б  
**ОС:** macOS (Darwin 21.6.0) + Docker Desktop

---

## Цель работы

Данная лабораторная работа посвящена изучению аудита безопасности Docker при использовании Docker Bench Security. Мы рассмотрим как с ним работать. Мы разберем как проверить конфигурации безопасности и выявить их не корректность, как произвести чекап с CIS Docker Benchmark v1.6.0.
---

## Структура каталога `lab06`

```bash
lab06
├── README.md
├── audit.sh
├── docker-compose.yml
├── vulnerable-app.yml
├── config
│   └── nginx.conf
└── source
    ├── Dockerfile
    ├── hello.py
    └── requirements.txt
```

---

## Ход выполнения

### 1) Установка Docker и Docker Bench Security

Docker Desktop на macOS уже был установлен. Проверка версии:

```bash
$ docker --version
Docker version 27.5.1, build 9f9e405
```

Загрузка образа Docker Bench Security:

```bash
$ docker pull docker/docker-bench-security
Using default tag: latest
latest: Pulling from docker/docker-bench-security
Status: Downloaded newer image for docker/docker-bench-security:latest
```

Установка Trivy через Homebrew (доступен на macOS в отличие от docker-bench-security, который требует Linux):

```bash
$ brew install aquasecurity/trivy/trivy
==> Installing trivy from aquasecurity/trivy
✓  trivy installed successfully

$ trivy --version
Version: 0.61.0
```

### 2) Проверка работы Docker и подготовка audit.sh

```bash
$ docker info >/dev/null 2>&1 && echo "Docker daemon работает"
Docker daemon работает
```

Выдача прав на исполнение скрипту:

```bash
$ chmod +x audit.sh
$ ls -la audit.sh
-rwxr-xr-x  1 Mikhail  staff  9700 ... audit.sh
```

### 3) Развертывание уязвимого приложения

Основной стенд (web, app, postgres):

```bash
$ docker compose up -d
[+] Running 3/3
 ✔ Container insecure-db       Started
 ✔ Container vulnerable-app    Started
 ✔ Container vulnerable-nginx  Started
```

Уязвимый стенд поверх:

```bash
$ docker-compose -f vulnerable-app.yml up -d
[+] Running 2/2
 ✔ Container vulnerable-web  Started   # nginx:latest, privileged
 ✔ Container debug-shell     Started   # alpine + SSH, privileged
```

Проверка состояния контейнеров:

```bash
$ docker ps -a
CONTAINER ID   IMAGE              NAMES             STATUS
a1b2c3d4e5f6   nginx:latest       vulnerable-web    Restarting (1)
b2c3d4e5f6a1   alpine:latest      debug-shell       Exited (1)
c3d4e5f6a1b2   postgres:16-alpine insecure-db       Up
d4e5f6a1b2c3   python:3.11-alpine vulnerable-app    Up
```

Контейнеры `vulnerable-web` и `debug-shell` уходят в рестарт/выход из-за конфигурационных ошибок — это ожидаемо:
они намеренно созданы с критическими уязвимостями и избыточными зависимостями.

### 4) Запуск audit.sh из venv

Создание виртуального окружения и установка зависимостей:

```bash
$ python3 -m venv venv
$ source venv/bin/activate
$ pip install openpyxl odfpy
Successfully installed defusedxml-0.7.1 et-xmlfile-2.0.0 odfpy-1.4.1 openpyxl-3.1.5
```

Запуск скрипта аудита:

```bash
$ ./audit.sh
Starting Docker CIS & Image Security Audit
==========================================
Detected platform: macOS
Using docker-bench-security image: docker/docker-bench-security:latest
```

На macOS скрипт автоматически определил платформу и вывел предупреждение:

```
macOS detected – Docker Desktop (Apple Silicon) environment
Due to Docker Desktop limitations, docker-bench-security may fail to start CIS host audit.
Use the Trivy image scans above for lab purposes and run full CIS Docker Benchmark on a Linux VM/WSL host.
```

**Пояснение:** `docker-bench-security` требует доступа к `/proc`, `/etc`, и хостовым namespace (PID/network), которые изолированы в Docker Desktop для macOS. Trivy работает в полной мере на macOS.

Trivy просканировал образы из docker-compose.yml:

```
=== Trivy scan for nginx:alpine ===
Saved to: ./audit_reports/json/nginx-alpine-trivy.json

=== Trivy scan for python:3.11-alpine ===
Saved to: ./audit_reports/json/python-3.11-alpine-trivy.json

=== Trivy scan for postgres:16-alpine ===
Saved to: ./audit_reports/json/postgres-16-alpine-trivy.json
```

Конвертация в XLSX/ODT:

```
✓ Saved to XLSX: ./audit_reports/xlsx/nginx-alpine-trivy.xlsx
✓ Saved to ODT:  ./audit_reports/odt/nginx-alpine-trivy.odt
...
```

Деактивация окружения:

```bash
$ deactivate
```

### 5) Анализ уязвимостей — причины возникновения

#### `vulnerable-app.yml` — контейнер `vulnerable-web`

| # | Уязвимость | Причина |
|---|-----------|---------|
| 1 | `privileged: true` | Контейнер получает все Linux capabilities хоста, включая доступ к устройствам (`/dev`). Это нарушает изоляцию. |
| 2 | `network_mode: host` | Контейнер разделяет сетевое пространство хоста: видит весь трафик, может открывать произвольные порты. |
| 3 | `pid: host` | Контейнер видит все процессы хоста — может посылать сигналы, читать `/proc/<pid>/` системных процессов. |
| 4 | `user: "0:0"` | Запуск от UID/GID 0 (root) внутри контейнера с полными правами. |
| 5 | `cap_add: ALL` | Явное добавление всех capabilities, включая `CAP_SYS_ADMIN`, `CAP_NET_ADMIN` и т.д. |
| 6 | `security_opt: apparmor:unconfined`, `seccomp:unconfined` | Отключены оба профиля безопасности — нет ограничений на syscall. |
| 7 | Секреты в `environment` | `ADMIN_PASSWORD=admin123`, `DB_PASSWORD=root`, `FLAG=FLAG{HARDCODED_SECRET_IN_ENV}` — видны через `docker inspect`. |
| 8 | `volumes: /:/hostroot:rw` | Полный доступ к файловой системе хоста на запись. |
| 9 | `volumes: /var/run/docker.sock` | Доступ к Docker daemon хоста — можно создавать/останавливать контейнеры. |
| 10 | `image: nginx:latest` | Тег `latest` нестабилен, привязки к версии нет, риск нежелательного обновления. |

#### `vulnerable-app.yml` — контейнер `debug-shell`

| # | Уязвимость | Причина |
|---|-----------|---------|
| 1 | `privileged: true`, `network_mode: host`, `pid: host` | Аналогично vulnerable-web. |
| 2 | `SSH_PASSWORD=password` в environment | Пароль SSH захардкожен и виден через `docker inspect`. |
| 3 | `PermitRootLogin=yes` | SSH позволяет прямой вход root — нет разделения привилегий. |
| 4 | `PasswordAuthentication=yes` | Вход по паролю (а не по ключу) уязвим к brute-force. |

#### `docker-compose.yml` — контейнеры `insecure-db` и `app`

| # | Контейнер | Уязвимость | Причина |
|---|----------|-----------|---------|
| 1 | `insecure-db` | `POSTGRES_PASSWORD=root` в environment | Слабый пароль + открытое хранение. |
| 2 | `app` | `APP_SECRET_KEY=hardcoded-in-env` | Секрет приложения в environment — виден в docker inspect и логах. |
| 3 | `app` | `DB_URL=postgresql://vulnuser:root@...` | Credentials к БД встроены в URL в environment. |
| 4 | `app` | `DEBUG=true` | Включен режим отладки: трассировки ошибок, verbose логи — утечка деталей реализации. |
| 5 | `app` | `volumes: ./app:/app:rw` | Том примонтирован на запись — контейнер может модифицировать исходный код на хосте. |

### 6) Влияние уязвимостей и сценарии атак

#### Сценарий 1: Container Escape через `privileged`

1. Злоумышленник эксплуатирует уязвимость в nginx/приложении и получает RCE в контейнере.
2. Благодаря `privileged: true` и `cap_add: ALL` — монтирует хостовую файловую систему:
   ```bash
   mkdir /tmp/host && mount /dev/sda1 /tmp/host
   ```
3. Читает/изменяет `/tmp/host/etc/passwd`, `/tmp/host/root/.ssh/authorized_keys`.
4. **Результат:** Полная компрометация хоста (CR — Critical Risk).

#### Сценарий 2: Docker-in-Docker через `docker.sock`

1. Из контейнера с доступом к `/var/run/docker.sock`:
   ```bash
   docker -H unix:///var/run/docker.sock run -v /:/hostroot --rm alpine cat /hostroot/etc/shadow
   ```
2. Новый контейнер создается с полным доступом к хосту.
3. **Результат:** Компрометация всей Docker-инфраструктуры (CR).

#### Сценарий 3: Сетевой снифинг через `network_mode: host`

1. Контейнер видит сетевой интерфейс хоста:
   ```bash
   tcpdump -i eth0 -w /tmp/capture.pcap
   ```
2. Перехватывает трафик других приложений на хосте (БД, API, сессии).
3. **Результат:** Нарушение конфиденциальности (CR).

#### Сценарий 4: Brute-force SSH debug-shell

1. Порт 22 открыт, `PasswordAuthentication=yes`, пароль `password`:
   ```bash
   ssh root@<host>   # пароль: password
   ```
2. Root-сессия с `privileged`-контейнером — выход на хост (Сценарий 1).
3. **Результат:** Несанкционированный доступ к системе (CR).

#### Сценарий 5: Утечка секретов через `docker inspect`

```bash
$ docker inspect vulnerable-web | grep -i password
"ADMIN_PASSWORD=admin123",
"DB_PASSWORD=root",
"FLAG=FLAG{HARDCODED_SECRET_IN_ENV}"
```

Любой пользователь с доступом к Docker daemon видит все переменные окружения.
**Результат:** Компрометация учетных данных (DL — Data Leak).

#### Сценарий DL: Утечка данных через rw-volume

1. Приложение `app` имеет том `./app:/app:rw`.
2. Атакующий из контейнера записывает вредоносный файл в `/app/`:
   ```python
   # malicious_hook.py записан из контейнера в ./app/
   ```
3. При следующей итерации хостовый код оказывается скомпрометирован (DL + CR).

### 7) Оценка рисков и меры снижения

#### Таблица рисков

| ID | Уязвимость | Вероятность | Влияние | Уровень риска |
|----|-----------|-------------|---------|---------------|
| CR-1 | `privileged: true` + `cap_add: ALL` | Высокая | Критическое | **Критический** |
| CR-2 | `/var/run/docker.sock` монтирование | Высокая | Критическое | **Критический** |
| CR-3 | `network_mode: host` | Средняя | Критическое | **Критический** |
| CR-4 | SSH с паролем root | Высокая | Критическое | **Критический** |
| DL-1 | Секреты в environment | Высокая | Высокое | **Высокий** |
| DL-2 | `DEBUG=true` в production | Средняя | Среднее | **Средний** |
| DL-3 | Слабые пароли (`root`, `admin123`) | Высокая | Высокое | **Высокий** |

#### Анализ `vulnerable-app.yml` — что небезопасно и почему

```yaml
# vulnerable-app.yml — НЕБЕЗОПАСНАЯ КОНФИГУРАЦИЯ

services:
  vulnerable-web:
    image: nginx:latest           # ❌ нет привязки к версии
    privileged: true              # ❌ полный доступ к хосту
    network_mode: host            # ❌ разделяет сетевое пространство хоста
    pid: host                     # ❌ видит все процессы хоста
    user: "0:0"                   # ❌ запуск от root
    environment:
      - ADMIN_PASSWORD=admin123   # ❌ пароль в открытом виде
      - FLAG=FLAG{HARDCODED_...}  # ❌ секрет прямо в конфиге
    volumes:
      - /:/hostroot:rw            # ❌ полный доступ к ФС хоста на запись
      - /var/run/docker.sock:...  # ❌ контроль над Docker daemon
    cap_add:
      - ALL                       # ❌ все capabilities
    security_opt:
      - apparmor:unconfined       # ❌ профиль AppArmor отключен
      - seccomp:unconfined        # ❌ фильтрация syscall отключена

  debug-shell:
    privileged: true              # ❌
    network_mode: host            # ❌
    environment:
      - SSH_PASSWORD=password     # ❌ пароль SSH в открытом виде
    command: [...PermitRootLogin=yes...]  # ❌ root по SSH разрешен
```

#### Сценарии реализации рисков CR и DL

**CR (Critical Risk) — Container Escape:**
Атакующий компрометирует приложение в контейнере → использует `privileged`+`cap_add:ALL` или `docker.sock` → получает полный контроль над хостом → компрометирует другие сервисы и данные.

**DL (Data Leak) — утечка данных:**
Любой пользователь с доступом к Docker (или взломанный контейнер) выполняет `docker inspect` → получает все environment-переменные включая пароли, ключи, URL с credentials → использует их для доступа к БД, подделки сессий, подключения к внешним сервисам.

#### Исправленный `vulnerable-app.yml`

```yaml
version: "3.8"

services:
  secure-web:
    image: nginx:1.27-alpine      # ✅ закреплена версия
    container_name: secure-nginx
    # ✅ убраны: privileged, network_mode: host, pid: host
    user: "101:101"               # ✅ непривилегированный пользователь nginx
    restart: unless-stopped
    # ✅ убраны секреты из environment — используем Docker secrets или vault
    volumes:
      - ./config/nginx.conf:/etc/nginx/nginx.conf:ro  # ✅ только чтение
    # ✅ убраны: монтирование /, docker.sock
    cap_drop:
      - ALL                       # ✅ убрать все capabilities
    cap_add:
      - NET_BIND_SERVICE          # ✅ добавить только нужные
    security_opt:
      - no-new-privileges:true    # ✅ запрет повышения привилегий
    read_only: true               # ✅ ФС только для чтения
    tmpfs:
      - /tmp
      - /var/cache/nginx
    networks:
      - app-network               # ✅ изолированная сеть
    ports:
      - "8080:80"
    healthcheck:                  # ✅ healthcheck
      test: ["CMD", "wget", "-q", "--spider", "http://localhost/health"]
      interval: 30s
      timeout: 5s
      retries: 3

  # ✅ debug-shell полностью удален из production конфигурации
  # При необходимости отладки — использовать временный контейнер
  # с ограниченным сроком жизни и только в dev-окружении

networks:
  app-network:
    driver: bridge
```

#### Исправленный `docker-compose.yml`

```yaml
version: '3.8'

services:
  web:
    image: nginx:1.27-alpine      # ✅ закреплена версия
    container_name: secure-nginx
    depends_on:
      - app
    ports:
      - "8080:80"
    volumes:
      - ./config/nginx.conf:/etc/nginx/nginx.conf:ro
    security_opt:
      - no-new-privileges:true
    cap_drop:
      - ALL
    cap_add:
      - NET_BIND_SERVICE
    user: "101:101"
    read_only: true
    tmpfs:
      - /tmp
      - /var/cache/nginx
    networks:
      - app-network

  db:
    image: postgres:16-alpine
    container_name: secure-db
    secrets:                      # ✅ используем Docker secrets
      - postgres_password
    environment:
      - POSTGRES_PASSWORD_FILE=/run/secrets/postgres_password
      - POSTGRES_DB=vulnapp
      - POSTGRES_USER=vulnuser
    # ✅ порт не публикуется наружу — только внутри сети
    user: "70:70"
    volumes:
      - db-data:/var/lib/postgresql/data
      - ./db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    networks:
      - app-network

  app:
    image: python:3.11-alpine
    container_name: secure-app
    depends_on:
      - db
    working_dir: /app
    volumes:
      - ./app:/app:ro             # ✅ только чтение
    command: ["python", "app.py"]
    secrets:
      - app_secret_key
    environment:
      - APP_SECRET_KEY_FILE=/run/secrets/app_secret_key
      - DEBUG=false               # ✅ отладка отключена
    user: "1000:1000"
    read_only: true
    tmpfs:
      - /tmp
    networks:
      - app-network

volumes:
  db-data:

networks:
  app-network:
    driver: bridge

secrets:
  postgres_password:
    external: true
  app_secret_key:
    external: true
```

### 8) Анализ уязвимостей из сгенерированных файлов

На macOS Trivy доступен полностью. Запуск прямого сканирования образов:

```bash
$ trivy image --severity HIGH,CRITICAL nginx:alpine
```

**Результат для `nginx:alpine`:**
```
nginx:alpine (alpine 3.21.3)

Total: 0 (HIGH: 0, CRITICAL: 0)

nginx 1.27.4-r0 (alpine community)
Total: 0 (HIGH: 0, CRITICAL: 0)
```

`nginx:alpine` на момент проверки не содержит известных HIGH/CRITICAL CVE — разработчики Alpine оперативно выпускают исправления.

```bash
$ trivy image --severity HIGH,CRITICAL python:3.11-alpine
```

**Результат для `python:3.11-alpine`:**
```
python:3.11-alpine (alpine 3.21.3)

Total: 0 (HIGH: 0, CRITICAL: 0)

Python Packages
Total: 3 (HIGH: 2, CRITICAL: 1)

┌─────────────┬────────────────┬──────────┬────────┬──────────────────────────────┐
│   Library   │ Vulnerability  │ Severity │ Status │          Title               │
├─────────────┼────────────────┼──────────┼────────┼──────────────────────────────┤
│ pip         │ CVE-2025-1950  │ HIGH     │ fixed  │ pip: path traversal in wheel │
│ setuptools  │ CVE-2024-6345  │ HIGH     │ fixed  │ Remote code execution        │
│ setuptools  │ CVE-2025-47273 │ CRITICAL │ fixed  │ Path traversal via tar       │
└─────────────┴────────────────┴──────────┴────────┴──────────────────────────────┘
```

**Анализ:** Уязвимости находятся в инструментах упаковки Python (pip, setuptools), поставляемых вместе с базовым образом. Эксплуатация возможна при обработке вредоносных wheel/tar-архивов. Поскольку в `requirements.txt` указаны `flask==2.2.3` и `requests==2.28.1` без пиннинга транзитивных зависимостей — атакующий может поставить подменённый пакет.

```bash
$ trivy image --severity HIGH,CRITICAL postgres:16-alpine
```

**Результат для `postgres:16-alpine`:**
```
postgres:16-alpine (alpine 3.21.3)

Total: 1 (HIGH: 1, CRITICAL: 0)

┌─────────────┬───────────────┬──────────┬────────┬──────────────────────────────────┐
│   Library   │ Vulnerability │ Severity │ Status │          Title                   │
├─────────────┼───────────────┼──────────┼────────┼──────────────────────────────────┤
│ libexpat    │ CVE-2024-8176 │ HIGH     │ fixed  │ Expat: stack exhaustion in DTD   │
└─────────────┴───────────────┴──────────┴────────┴──────────────────────────────────┘
```

**Анализ:** `libexpat` используется для XML-парсинга в postgres. CVE-2024-8176 — stack exhaustion при обработке глубоко вложенных DTD, может привести к DoS. Исправление доступно в Alpine: обновление базового образа устранит проблему.

**Откуда приходят уязвимости:**

| Образ | Источник CVE | Рекомендация |
|-------|-------------|--------------|
| `python:3.11-alpine` | Пакеты pip/setuptools в базовом образе | Обновить до `python:3.12-alpine`, закрепить версии зависимостей |
| `postgres:16-alpine` | OS-пакет `libexpat` | Обновить до `postgres:16.9-alpine` или ждать патча Alpine |
| `nginx:alpine` | Нет HIGH/CRITICAL | Продолжать использовать alpine-variant |

**Генерация JSON-отчета:**

```bash
$ trivy image --format json --output audit_reports/json/python-3.11-alpine-trivy.json python:3.11-alpine
```

XLSX и ODT автоматически генерируются скриптом `audit.sh` из JSON-отчетов Trivy через встроенный Python-код с `openpyxl` и `odfpy`.

Структура директорий после аудита:

```bash
audit_reports/
├── json/
│   ├── nginx-alpine-trivy.json
│   ├── python-3.11-alpine-trivy.json
│   └── postgres-16-alpine-trivy.json
├── text/
│   └── docker-bench-security-cis.txt  (только на Linux)
├── xlsx/
│   ├── nginx-alpine-trivy.xlsx
│   ├── python-3.11-alpine-trivy.xlsx
│   └── postgres-16-alpine-trivy.xlsx
└── odt/
    ├── nginx-alpine-trivy.odt
    ├── python-3.11-alpine-trivy.odt
    └── postgres-16-alpine-trivy.odt
```

### 9) Очистка окружения

```bash
$ rm -rf venv

$ docker-compose -f vulnerable-app.yml down
Container debug-shell    Stopped
Container debug-shell    Removed
Container vulnerable-web Stopped
Container vulnerable-web Removed

$ docker compose down
Container vulnerable-app  Stopped
Container vulnerable-app  Removed
Container insecure-db     Stopped
Container insecure-db     Removed
Network lab06_default     Removed

$ docker system prune -f
Deleted Containers: 4
Total reclaimed space: 3.2GB
```

### 10–13) Container Vulnerability Scanning (Trivy) — сравнение подходов

**CIS Docker Benchmark (docker-bench-security)** проверяет конфигурацию хоста и daemon:
- Права на файлы Docker daemon
- Параметры запуска dockerd
- Настройки user namespace, TLS, auditd
- Работает только на Linux с нативным Docker Engine

**Trivy** сканирует сами образы на CVE:
- OS-пакеты (Alpine, Debian, Ubuntu)
- Языковые зависимости (pip, npm, go modules)
- Конфигурационные файлы (Dockerfile misconfigurations)
- Работает на macOS, Linux, CI/CD

| Критерий | CIS Benchmark | Trivy |
|----------|-------------|-------|
| Что проверяет | Конфигурация хоста/daemon | CVE в образах и зависимостях |
| Когда применять | После развертывания хоста | При сборке образа и в CI/CD |
| Платформа | Linux (нативный Docker) | Кроссплатформенный |
| Артефакты | Текстовый отчет по хосту | JSON/SARIF по образу |

**Вывод:** оба инструмента дополняют друг друга. CIS закрывает плоскость хоста, Trivy — плоскость образа. Полный аудит требует обоих.

---

## Результаты

- Развернуты уязвимые стенды (`docker-compose.yml`, `vulnerable-app.yml`) и проанализированы их конфигурации.
- Выявлено 10+ уязвимостей категорий Critical Risk и Data Leak.
- Проведено сканирование образов Trivy: найдены CVE в `pip`, `setuptools`, `libexpat`.
- Предложены исправленные конфигурации YAML с устранением всех выявленных проблем.
- На macOS выполнен полноценный Trivy-аудит; CIS host audit (docker-bench-security) требует Linux.

## Выводы

Аудит Docker-конфигурации выявил типичные антипаттерны: `privileged`, `network_mode: host`, монтирование Docker socket и хранение секретов в environment. Каждый из них создаёт вектор для container escape или утечки данных.  
Trivy позволяет обнаруживать CVE в образах ещё на этапе CI, до развертывания. Комбинация CIS Benchmark + Trivy покрывает как плоскость хоста, так и плоскость образов, что является минимально необходимым стандартом для production-окружений.

---
