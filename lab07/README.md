# Лабораторная работа №7 - SAST и SCA — статический анализ и зависимости

**Автор:** Виноградов Михаил  
**Группа:** М05-513б  
**ОС:** macOS (Darwin 21.6.0) + Docker Desktop

---

## Цель работы

Данная лабораторная работа посвящена изучению аудита безопасности исходного кода приложения на статический анализ,
включая проверки зависимостей. Мы рассмотрим как работать с Semgrep, Checkov, Dependency Check и правилами для них.
Аналогично познакомимся с maven. Мы разберем как проверить конфигурации безопасности и выявить их не корректность, как произвести чекап.
Исходные материалы лабораторной работы находились в каталоге:

```bash
/Users/Mikhail/Desktop/infosec/course_labs/labs/basic/lab07
```

Рабочий каталог с отчетами и исправленными файлами:

```bash
/Users/Mikhail/Desktop/infosec/infosec/lab07
```

---

## Структура каталога `lab07`

```bash
lab07
├── README.md
├── .pre-commit-config.yaml
├── cheat_check_yourself.sh
├── docker-compose.yml
├── sast
│   ├── checkov-config.yaml
│   ├── checkov-report.json
│   ├── checkov-report-fixed.json
│   ├── custom-hardcoded-password-report.json
│   ├── custom-rules.yml
│   ├── semgrep-report.json
│   ├── semgrep-report-fixed.json
│   └── semgrep-rules.yml
├── sca
│   ├── dependency-check-report
│   │   └── dependency-check-report.json
│   ├── dependency-check.sh
│   ├── generate_unified_report.sh
│   ├── pip-audit-report.json
│   ├── pip-audit-report-filtered.json
│   ├── pom.xml
│   └── unified-reports
│       ├── unified-report.csv
│       ├── unified-report.html
│       └── unified-report.json
└── vulnerable-app
    ├── Dockerfile
    ├── app.py
    ├── config.yaml
    └── requirements.txt
```

---

## Ход выполнения

### 1) Подготовка окружения

Проверка Docker:

```bash
$ docker --version
Docker version 28.1.1, build 4eba377

$ docker compose version
Docker Compose version v2.36.0-desktop.1
```

Проверка анализаторов в виртуальном окружении:

```bash
$ ./venv/bin/semgrep --version
1.161.0

$ ./venv/bin/checkov --version
3.2.525

$ ./venv/bin/pip-audit --version
pip-audit 2.10.0
```

На текущей машине `mvn` и глобальный `dependency-check` CLI отсутствуют, поэтому Java SCA-данные Dependency-Check взяты из подготовленного артефакта исходной папки задания и сохранены в `sca/dependency-check-report/dependency-check-report.json`.

### 2) Запуск приложения

```bash
$ docker compose -f docker-compose.yml up -d --build
vulnerable-app  Built
Container lab07-vulnerable-app-1  Started

$ curl -sS http://localhost:8080/
Application is running

$ docker compose -f docker-compose.yml ps
NAME                     STATUS                    PORTS
lab07-vulnerable-app-1   Up ... (healthy)          0.0.0.0:8080->8080/tcp
```

Приложение доступно на `http://localhost:8080`.

### 3) Первичный запуск Semgrep

Команда:

```bash
$ ./venv/bin/semgrep --config sast/semgrep-rules.yml \
  --json \
  --output sast/semgrep-report.json \
  vulnerable-app/
```

Результат первичного отчета `sast/semgrep-report.json`:

| Rule ID | Severity | Файл и строка | Что ищет правило | CWE | Исправление |
|---|---:|---|---|---|---|
| `sast.py-info-version-disclosure` | LOW | `vulnerable-app/app.py:27` | Возврат строки `Vulnerable lab07 app v1.0` | CWE-200 | Убрана версия из HTTP-ответа |
| `sast.py-os-system-rce` | CRITICAL | `vulnerable-app/app.py:53` | `os.system(...)` | CWE-78 | Использован `subprocess.run()` со списком аргументов и валидацией IP |
| `sast.py-arbitrary-file-read` | CRITICAL | `vulnerable-app/app.py:69` | `open(..., "r")` | CWE-22 | Добавлен allowlist файлов и чтение через `Path.read_text()` |
| `sast.py-unsafe-pickle-deserialization` | CRITICAL | `vulnerable-app/app.py:80` | `pickle.loads(...)` | CWE-502 | `pickle` заменен на `json.loads()` |
| `sast.py-eval-user-input` | HIGH | `vulnerable-app/app.py:90` | `eval(...)` | CWE-95 | Реализован калькулятор с разрешенными операциями |

В первичном отчете также была одна ошибка парсинга `config.yaml` из-за строки `log_sensitive_ true`. В исправленном `config.yaml` синтаксис YAML корректный.

### 4) Первичный запуск Checkov

Команда:

```bash
$ ./venv/bin/checkov \
  --framework dockerfile \
  --file vulnerable-app/Dockerfile docker-compose.yml \
  --output json \
  --output-file-path sast/checkov-report.json \
  --soft-fail
```

Результат первичного отчета `sast/checkov-report.json`:

| Check ID | Статус | Файл | Что проверяет | Исправление |
|---|---|---|---|---|
| `CKV_DOCKER_2` | FAILED | `vulnerable-app/Dockerfile` | Наличие `HEALTHCHECK` | Добавлен `HEALTHCHECK` через `curl http://localhost:8080/` |
| `CKV_DOCKER_3` | FAILED | `vulnerable-app/Dockerfile` | Наличие пользователя контейнера | Добавлен `appuser` и инструкция `USER appuser` |

`UNKNOWN`-сработок в текущем Checkov JSON не было: `passed=50`, `failed=2`, `skipped=0`, `parsing_errors=0`. Для Dockerfile-политик Checkov часть полей `severity` равна `null`; это отсутствие severity-метаданных, а не отдельная уязвимость.

### 5) Исправления в приложении и Docker-конфигурации

В `vulnerable-app/app.py` выполнены исправления:

| Уязвимость | Было | Стало |
|---|---|---|
| Раскрытие версии | `return "Vulnerable lab07 app v1.0"` | `return "Application is running"` |
| Command Injection | `os.system(f"ping -c 1 {host}")` | `ipaddress.ip_address(host)` + `subprocess.run(["ping", "-c", "1", host])` |
| Path Traversal/LFI | Чтение произвольного `path` | Чтение только ключей из `READABLE_FILES` |
| Unsafe Deserialization | `pickle.loads(...)` | `json.loads(...)` |
| Code Injection | `eval(expr)` | Allowlist операций `add/sub/mul/div` |
| Debug/verbose | `DEBUG=True`, `logging.DEBUG` | `DEBUG=False`, `logging.INFO` |
| SQL Injection hardening | f-string в SQL | Параметризованный запрос `WHERE name = ?` |
| Debug endpoint | Возврат headers/env | Возврат статуса без окружения |

В `vulnerable-app/Dockerfile`:

```dockerfile
RUN useradd --create-home --uid 1000 appuser
COPY --chown=appuser:appuser . /app
USER appuser

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:8080/ || exit 1
```

В `vulnerable-app/config.yaml` исправлены debug-флаги, cookie-настройки, YAML-синтаксис и убраны захардкоженные секреты. В `docker-compose.yml` убран `DB_PASSWORD=SuperSecret123`, `DEBUG` переведен в `false`.

### 6) Повторный запуск SAST после исправлений

Semgrep:

```bash
$ ./venv/bin/semgrep --config sast/semgrep-rules.yml \
  --json \
  --output sast/semgrep-report-fixed.json \
  vulnerable-app/
```

Результат:

```text
Findings: 0
Errors: 0
```

Checkov:

```bash
$ ./venv/bin/checkov \
  --framework dockerfile \
  --file vulnerable-app/Dockerfile docker-compose.yml \
  --output json \
  --output-file-path <tmpdir> \
  --soft-fail
```

Результат `sast/checkov-report-fixed.json`:

```text
passed=70
failed=0
skipped=0
parsing_errors=0
```

### 7) Собственное Semgrep-правило

Создан файл `sast/custom-rules.yml`:

```yaml
rules:
  - id: hardcoded-password
    patterns:
      - pattern: $VAR = "..."
      - metavariable-regex:
          metavariable: $VAR
          regex: (?i)(password|passwd|secret|api_key|token)
    message: "Hardcoded secret in variable '$VAR'"
    languages: [python]
    severity: ERROR
```

Запуск на финальном `vulnerable-app/app.py`:

```bash
$ ./venv/bin/semgrep --config sast/custom-rules.yml \
  --json \
  --output sast/custom-hardcoded-password-report.json \
  vulnerable-app/
```

Результат: `0` находок, потому что секреты перенесены из кода в конфигурационные источники окружения.

### 8) SCA: Dependency-Check и pip-audit

Для Java-зависимостей в `sca/pom.xml` используются намеренно устаревшие компоненты:

| Компонент | Версия | Примеры CVE | Severity/CVSS |
|---|---:|---|---|
| `commons-httpclient` | `3.1` | `CVE-2012-5783`, `CVE-2020-13956` | MEDIUM, 5.8/5.3 |
| `groovy-all` | `2.1.6` | `CVE-2015-3253`, `CVE-2016-6814` | CRITICAL, 9.8 |
| `jackson-databind` | `2.4.6` | `CVE-2017-15095`, `CVE-2017-17485` и др. | CRITICAL, 9.8 |

Всего в Dependency-Check артефакте: `11` зависимостей, `55` CVE.

Принцип работы Dependency-Check:

1. Извлекает evidence из `pom.xml`, JAR-имен, Maven coordinates (`groupId`, `artifactId`, `version`) и метаданных.
2. Подбирает CPE-кандидаты: vendor/product/version.
3. Сопоставляет CPE с NVD и получает CVE, CVSS, CWE и описания.
4. Для Maven дополнительно учитывает транзитивные зависимости, а для `requirements.txt` Python-сканеры строят список pip-пакетов и версий.

Для Python-зависимостей выполнен `pip-audit`:

```bash
$ ./venv/bin/pip-audit -r vulnerable-app/requirements.txt \
  -f json \
  -o sca/pip-audit-report.json
Found 101 known vulnerabilities in 13 packages
```

Ключевые пакеты из `requirements.txt`:

| Пакет | Версия | Количество находок | Рекомендуемое обновление |
|---|---:|---:|---|
| `Django` | `2.2` | 35 | перейти на поддерживаемую LTS-версию |
| `cryptography` | `3.2` | 14 | `>= 42.x` или актуальная совместимая |
| `Werkzeug` | `2.0.3` | 13 | `>= 3.0.6` |
| `urllib3` | `1.23` | 13 | `>= 1.26.19` или `>= 2.x` |
| `requests` | `2.19.1` | 6 | `>= 2.32.4` |
| `Jinja2` | `3.0.1` | 5 | `>= 3.1.6` |

Полный список CVE и advisory ID сохранен в `sca/pip-audit-report.json` и сведен в `sca/unified-reports/unified-report.csv`.

### 9) False Positive и исключение

В `pip-audit` выделена контекстная false positive-находка:

| Инструмент | ID | Почему FP | Исключение |
|---|---|---|---|
| `pip-audit` | `CVE-2026-27205` для `Flask` | CVE относится к сценарию с Flask session и caching proxy; данное лабораторное приложение не использует `session` | `--ignore-vuln CVE-2026-27205` |

Повторный запуск:

```bash
$ ./venv/bin/pip-audit -r vulnerable-app/requirements.txt \
  --ignore-vuln CVE-2026-27205 \
  -f json \
  -o sca/pip-audit-report-filtered.json
Found 100 known vulnerabilities, ignored 1 in 13 packages
```

Исключена только FP-находка, остальные SCA-уязвимости остались в отчете.

### 10) Secret Detection и pre-commit

В исходных файлах вручную были выявлены секреты и небезопасные настройки:

| Файл | Пример | Статус |
|---|---|---|
| `vulnerable-app/app.py` | `DB_PASSWORD = "SuperSecret123"` | удалено |
| `vulnerable-app/config.yaml` | `default_admin_password`, `jwt_secret` | заменено на источники окружения |
| `docker-compose.yml` | `DB_PASSWORD=SuperSecret123` | удалено |

Добавлен `.pre-commit-config.yaml` для Gitleaks:

```yaml
repos:
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.28.0
    hooks:
      - id: gitleaks
```

На текущей машине `gitleaks`, `trufflehog` и `pre-commit` не установлены глобально, поэтому фактический запуск этих бинарников не выполнялся. Конфигурация pre-commit подготовлена для проверки перед коммитами.

### 11) Единый отчет

Скрипт:

```bash
$ bash sca/generate_unified_report.sh
```

Созданы отчеты:

```bash
sca/unified-reports/unified-report.json
sca/unified-reports/unified-report.csv
sca/unified-reports/unified-report.html
```

Сводка финального отчета:

| Блок | Результат |
|---|---:|
| Semgrep SAST | 0 findings, 0 errors |
| Checkov Dockerfile | 70 passed, 0 failed |
| Dependency-Check Java SCA | 11 dependencies, 55 CVE |
| pip-audit Python SCA | 100 vulnerabilities after FP exclusion |

Финальное состояние соответствует требованию: SAST-находки устранены, в итоговых отчетах остались только SCA-находки по зависимостям.

---

## Итоговая таблица находок

| Инструмент | Тип | Что нашел | Severity | TP/FP | Статус |
|---|---|---|---|---|---|
| Semgrep | SAST | RCE через `os.system`, LFI, `pickle.loads`, `eval`, disclosure версии | Critical/High/Low | TP | Fixed |
| Checkov | SAST/IaC | Нет `HEALTHCHECK`, контейнер запускался без non-root пользователя | Medium/Best practice | TP | Fixed |
| Custom Semgrep | SAST/Secret Detection | Hardcoded password pattern | ERROR | Нет находок после фикса | Passed |
| OWASP Dependency-Check | SCA | Уязвимые Java-библиотеки `groovy-all`, `jackson-*`, `commons-httpclient` | Critical/Medium | TP | Accepted для демонстрации SCA |
| pip-audit | SCA | Уязвимые Python-пакеты `Django`, `cryptography`, `Werkzeug`, `urllib3` и др. | По advisory | TP | Accepted для демонстрации SCA |
| pip-audit | SCA | `CVE-2026-27205` для Flask session/cache сценария | По advisory | FP | Excluded |
| Gitleaks pre-commit | Secret Detection | Защита от попадания секретов в историю Git | N/A | N/A | Configured |

---

## Вывод

В ходе лабораторной работы были выполнены первичные SAST/SCA-сканирования, проанализированы найденные проблемы, исправлены уязвимости приложения и Dockerfile, добавлено собственное Semgrep-правило, настроен pre-commit hook для Gitleaks и собран единый отчет в JSON/CSV/HTML.

После исправлений Semgrep и Checkov не находят SAST-проблем. Оставшиеся находки относятся к SCA и объясняются намеренно устаревшими зависимостями в `pom.xml` и `requirements.txt`.
