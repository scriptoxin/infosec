# Лабораторная работа №5 - Docker — контейнеризация приложений

**Автор:** Виноградов Михаил  
**Группа:** М05-513б  
**ОС:** macOS (Darwin 21.6.0)

---

## Цель работы

Данная лабораторная работа посвящена изучению Docker и как с ним работать. Эта лабораторная работа послужит подпоркой для старта в выявлении и определении уязвимостей на уровне сканирования контейнеров при сборке приложений.

---

## Структура `lab05`

```bash
lab05
├── README.md
├── docker-compose.yml
├── client/
├── server/
└── source/
    ├── Dockerfile
    ├── hello.py
    ├── lab02_hello.py
    ├── requirements.txt
    ├── hello.tar
    └── hello_your_project.tar
```

---

## Ход выполнения

### 1) Проверка Docker и buildx

```bash
$ docker --version
Docker version 28.1.1, build 4eba377

$ docker buildx version
github.com/docker/buildx v0.23.0-desktop.1 ...

$ docker run --rm hello-world
Hello from Docker!
```

Пояснение:
- `docker --version` и `docker buildx version` проверяют установленный Docker/BuildKit.
- `docker run hello-world` проверяет, что демон Docker работает и умеет грузить образ из registry.

### 2) Сборка и запуск образа в `source`

```bash
$ docker buildx build -t hello-appsec-world .
$ docker run --rm hello-appsec-world
Hello AppSec World!
Python version: 3.11.15 ...
```

Пояснение:
- `buildx build -t ... .` собирает образ по `Dockerfile` в текущем контексте.
- `docker run --rm` запускает контейнер и удаляет его после завершения.


Сохранение/загрузка:

```bash
$ docker save -o hello.tar hello-appsec-world
$ docker load -i hello.tar
Loaded image: hello-appsec-world:latest
```

### 3) Аудит безопасности `source/Dockerfile`

Проверка по чеклисту:
- **Базовый образ:** `python:3.11-slim` (официальный, с пиннингом по тегу, но не по digest).
- **Multi-stage:** используется (`builder` + runtime), сокращает мусор в финальном образе.
- **USER:** изначально отсутствовал (контейнер стартовал от root), позже исправлено.
- **COPY:** доработан на избирательный `COPY lab02_hello.py`, а не `COPY . .`.
- **.dockerignore:** добавлен.
- **Секреты в Dockerfile:** не обнаружены.
- **requirements:** версии зависимостей зафиксированы (`==`).

### 4) Добавление `.dockerignore` и сравнение

Создан файл `source/.dockerignore`:

```text
.git
.gitignore
__pycache__
*.pyc
venv
.env
*.tar
*.md
```

Проверка размера:

```bash
$ docker images hello-appsec-world
hello-appsec-world   latest   ...   216MB
```

Из-за малого контекста в этом проекте размер практически не изменился, но правило безопасности корректное: без `.dockerignore` в контекст могут попасть архивы, markdown и временные файлы.

### 5) Замена скрипта на файл из прошлой лабораторной

Из `lab02` взят `exmpl_hello.py`, сохранен как `source/lab02_hello.py`.

В `source/Dockerfile`:
- заменено `COPY hello.py .` на `COPY lab02_hello.py .`;
- `CMD` изменен на запуск `lab02_hello.py`;
- добавлен непривилегированный пользователь:
  - `RUN useradd -m -u 10001 appuser`
  - `USER appuser`

### 6) Пересборка, архив и хеш-суммы

```bash
$ docker build -t hello-appsec-world .
$ docker run --rm hello-appsec-world
hello appsec world   # цветной вывод

$ docker save -o hello_your_project.tar hello-appsec-world
$ docker load -i hello_your_project.tar
Loaded image: hello-appsec-world:latest

$ shasum -a 256 hello_your_project.tar
bd002e30... hello_your_project.tar

$ shasum -a 256 hello.tar
25ea7729... hello.tar
```

Хеши различаются, что ожидаемо: содержимое слоев и метаданные образов отличаются.

Проверка `image.tar`:

```bash
$ docker load -i image.tar
open image.tar: no such file or directory
```

В текущем каталоге `source` файл `image.tar` отсутствует.

### 7) Зависимости в `requirements.txt`

Используется формат с пиннингом:

```text
flask==2.2.3
requests==2.28.1
```

### 8) Анализ слоев и размера

```bash
$ docker history hello-appsec-world
IMAGE          CREATED          CREATED BY                                      SIZE      COMMENT
acf7c753364b   33 minutes ago   CMD ["python" "lab02_hello.py"]                 0B        buildkit.dockerfile.v0
<missing>      33 minutes ago   USER appuser                                    0B        buildkit.dockerfile.v0
<missing>      33 minutes ago   RUN /bin/sh -c useradd -m -u 10001 appuser #…   69.6kB    buildkit.dockerfile.v0
<missing>      33 minutes ago   ENV PYTHONUNBUFFERED=1                          0B        buildkit.dockerfile.v0
<missing>      33 minutes ago   COPY lab02_hello.py . # buildkit                12.3kB    buildkit.dockerfile.v0
<missing>      34 minutes ago   RUN /bin/sh -c pip install --no-index --find…   21.2MB    buildkit.dockerfile.v0
<missing>      34 minutes ago   COPY requirements.txt . # buildkit              12.3kB    buildkit.dockerfile.v0
<missing>      34 minutes ago   COPY /wheels /wheels # buildkit                 1.09MB    buildkit.dockerfile.v0
<missing>      34 minutes ago   WORKDIR /hello                                  8.19kB    buildkit.dockerfile.v0
<missing>      8 days ago       CMD ["python3"]                                 0B        buildkit.dockerfile.v0
<missing>      8 days ago       RUN /bin/sh -c set -eux;  for src in idle3 p…   16.4kB    buildkit.dockerfile.v0
<missing>      8 days ago       RUN /bin/sh -c set -eux;   savedAptMark="$(a…   48.4MB    buildkit.dockerfile.v0
<missing>      8 days ago       ENV PYTHON_SHA256=272179ddd9a2e41a0fc8e42e33…   0B        buildkit.dockerfile.v0
<missing>      8 days ago       ENV PYTHON_VERSION=3.11.15                      0B        buildkit.dockerfile.v0
<missing>      8 days ago       ENV GPG_KEY=A035C8C19219BA821ECEA86B64E628F8…   0B        buildkit.dockerfile.v0
<missing>      8 days ago       RUN /bin/sh -c set -eux;  apt-get update;  a…   4.94MB    buildkit.dockerfile.v0
<missing>      8 days ago       ENV LANG=C.UTF-8                                0B        buildkit.dockerfile.v0
<missing>      8 days ago       ENV PATH=/usr/local/bin:/usr/local/sbin:/usr…   0B        buildkit.dockerfile.v0
<missing>      9 days ago       # debian.sh --arch 'amd64' out/ 'trixie' '@1…   87.4MB    debuerreotype 0.17

$ docker images hello-appsec-world
REPOSITORY           TAG       IMAGE ID       CREATED          SIZE
hello-appsec-world   latest    acf7c753364b   34 minutes ago   216MB
```

Фактический размер: ~`216MB`.  
Наиболее тяжелые слои связаны с базовым `python:3.11-slim` и установкой зависимостей.

### 9) Проверка пользователя контейнера

```bash
$ docker run --rm hello-appsec-world whoami
appuser

$ docker run --rm hello-appsec-world id
uid=10001(appuser) gid=10001(appuser) groups=10001(appuser)
```

Контейнер теперь запускается не от root.

### 10) Docker Hub и создание контейнеров `first/second`

Создание контейнеров:

```bash
$ docker container create --name first hello-appsec-world
$ docker container create --name second hello-appsec-world
$ docker ps -a --filter name=first --filter name=second
CONTAINER ID   IMAGE          COMMAND                  CREATED          STATUS    PORTS     NAMES
2e4c706cb8dd   4b46df523df0   "python lab02_hello.…"   46 minutes ago   Created             second
0af78b6055fe   4b46df523df0   "python lab02_hello.…"   47 minutes ago   Created             first
```

Результат: оба контейнера в статусе `Created`.

```bash
$ docker login
Authenticating with existing credentials... [Username: scriptoxin]

i Info → To login with a different account, run 'docker logout' followed by 'docker login'


Login Succeeded

$ docker push scriptoxin/hello-appsec-world
Using default tag: latest
The push refers to repository [docker.io/scriptoxin/hello-appsec-world]
412fea09e180: Waiting 
7ccd73948dde: Waiting 
3531af2bc2a9: Pushed 
f3ba2250c524: Pushed 
add28282a866: Pushed 
75325ba14ac4: Pushed 
5e7a40e1d69b: Pushed 
43e367555b9d: Pushed 
91ff8760033c: Pushed 
3f04330626f3: Pushed 
d9f1ae5af788: Pushed 
latest: digest: sha256:acf7c753364b1530719b34013bf7d19d2ed8200c303a6653d0e48f53a313fc85 size: 856
$ docker inspect scriptoxin/hello-appsec-world
[
    {
        "Id": "sha256:acf7c753364b1530719b34013bf7d19d2ed8200c303a6653d0e48f53a313fc85",
        "RepoTags": [
            "hello-appsec-world:latest",
            "scriptoxin/hello-appsec-world:latest"
        ],
        "RepoDigests": [
            "hello-appsec-world@sha256:acf7c753364b1530719b34013bf7d19d2ed8200c303a6653d0e48f53a313fc85",
            "scriptoxin/hello-appsec-world@sha256:acf7c753364b1530719b34013bf7d19d2ed8200c303a6653d0e48f53a313fc85"
        ],
        "Parent": "",
        "Comment": "buildkit.dockerfile.v0",
        "Created": "2026-04-30T08:50:02.670814996Z",
        "DockerVersion": "",
        "Author": "",
        "Config": {
            "Hostname": "",
            "Domainname": "",
            "User": "appuser",
            "AttachStdin": false,
            "AttachStdout": false,
            "AttachStderr": false,
            "Tty": false,
            "OpenStdin": false,
            "StdinOnce": false,
            "Env": [
                "PATH=/usr/local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
                "LANG=C.UTF-8",
                "GPG_KEY=A035C8C19219BA821ECEA86B64E628F8D684696D",
                "PYTHON_VERSION=3.11.15",
                "PYTHON_SHA256=272179ddd9a2e41a0fc8e42e33dfbdca0b3711aa5abf372d3f2d51543d09b625",
                "PYTHONUNBUFFERED=1"
            ],
            "Cmd": [
                "python",
                "lab02_hello.py"
            ],
            "ArgsEscaped": true,
            "Image": "",
            "Volumes": null,
            "WorkingDir": "/hello",
            "Entrypoint": null,
            "OnBuild": null,
            "Labels": null
        },
        "Architecture": "amd64",
        "Os": "linux",
        "Size": 53033004,
        "GraphDriver": {
            "Data": null,
            "Name": "overlayfs"
        },
        "RootFS": {
            "Type": "layers",
            "Layers": [
                "sha256:6d7c150df58d41c351cd9b03f1cda7a9a23d6fc91436e2bf0f098c6dd78c9c55",
                "sha256:fa1aec8230350aec33b1ea2bf41dcab77f0cac7e509ee344dae49cb5098e4f27",
                "sha256:248c30140986d3a122b24d7f494e47c7b94c0012fa719553af79e2b64648bd7a",
                "sha256:2360b28b46605ab7f59674ea7647861778e22bd6f2442d1fdfb04a93787028d7",
                "sha256:60ebbcf0f272cd187f4a71f199a4714c67248674e3b5173804bfe41b943d746b",
                "sha256:9db9ff95528fe7c1b9c29dbf4fe587320430d9e4527aea6178a6fe3ba563ef90",
                "sha256:6f7656378ca6b3b696f674f86c0cbd16f055ad8e4cbf2dae47c9e0c7e4021f42",
                "sha256:83401b596eb100f553ec87891b9a13570b4ecc75d651488a4019abbe3826a698",
                "sha256:508cd0798dcf2c4013453778ccf7d2f30ad7e7fba46411ced567ddb98cb93a32",
                "sha256:240082acc9c21aa98f7a87be7e98f57f225afc491f1fdb4859822fd18bd0f7fd"
            ]
        },
        "Metadata": {
            "LastTagTime": "2026-04-30T09:32:29.308155692Z"
        },
        "Descriptor": {
            "mediaType": "application/vnd.oci.image.index.v1+json",
            "digest": "sha256:acf7c753364b1530719b34013bf7d19d2ed8200c303a6653d0e48f53a313fc85",
            "size": 856,
            "annotations": {
                "io.containerd.image.name": "docker.io/library/hello-appsec-world:latest",
                "org.opencontainers.image.ref.name": "latest"
            }
        }
    }
]
```

Попытки pull из `geminishkv/...` и `geminishkvdev/...` не дали валидного образа для текущей платформы. Возникают ошибки доступа

### 11) Изоляция namespaces внутри Ubuntu-контейнера

```bash
$ docker run --rm ubuntu bash -c "whoami; id; ps aux | sed -n '1,5p'; cat /etc/os-release | sed -n '1,6p'; hostname; ls /proc/1/ns"
```

Наблюдения:
- пользователь внутри контейнера по умолчанию `root` (`uid=0`);
- видны процессы контейнера (PID namespace);
- отдельный hostname (UTS namespace);
- список `cgroup/ipc/mnt/net/pid/user/uts` подтверждает изоляцию namespaces.

### 12) Лимиты ресурсов

```bash
$ docker run -d --name stress-test --memory=64m --cpus=0.5 ubuntu sleep 300
$ docker stats stress-test --no-stream
$ docker rm -f stress-test
```

`docker stats` показал лимит `64MiB` и ограничение CPU.  
Если процесс превысит лимит памяти, контейнер может быть убит OOM killer.

### 13) Docker-сеть и связность контейнеров

```bash
$ docker network create lab05-net
$ docker run -d --name net-a --network lab05-net nginx
$ docker run --rm --network lab05-net ubuntu bash -c "apt update >/dev/null && apt install -y iputils-ping >/dev/null && ping -c 3 net-a"
```

`ping net-a` успешен (0% packet loss), значит DNS-резолвинг имен контейнеров в сети Docker работает.

### 14) Docker Compose (пункты 16-18)

Запуск:

```bash
$ docker compose up --build -d
$ docker compose ps
NAME           IMAGE          COMMAND           SERVICE   CREATED          STATUS          PORTS
lab05-server   lab05-server   "python app.py"   server    13 seconds ago   Up 12 seconds   0.0.0.0:8000->8000/tcp
```

Проверка:

```bash
$ curl -i http://localhost:8000
HTTP/1.1 200 OK
...
```

Остановка/очистка:

```bash
$ docker ps -a
$ docker ps -q
$ docker images
$ docker ps -q | xargs docker stop
$ docker compose down
```

### 15) Доработка `docker-compose.yml` (пункт 19)
Доработано:
- удалено устаревшее поле `version`;
- задано явное имя сети `lab05-app-net`;
- добавлены `container_name` для `server` и `client`.

Проверка после доработки:

```bash
$ docker compose up --build -d
$ docker compose ps
$ curl -i http://localhost:8000
$ docker compose down
```

Все команды выполнились успешно.

---

## Результаты

- Выполнены сборка/запуск образов, архивирование, анализ слоев, проверка пользователя, сети и лимитов.
- Сценарий с `docker compose` работает стабильно, endpoint доступен по `http://localhost:8000`.
- `Dockerfile` исправлен: избирательный `COPY`, запуск от непривилегированного `USER`.

## Выводы

Практика показала, что безопасность контейнеров зависит не только от уязвимостей в пакетах, но и от качества `Dockerfile` и compose-конфигурации.  
Ключевые меры снижения риска: минимизация контекста (`.dockerignore`), отказ от запуска от root, контроль зависимостей и явные ограничения ресурсов.  
