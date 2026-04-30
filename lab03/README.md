# Лабораторная работа №3 - Nmap, сканирование сети и анализ поверхности атаки

**Автор:** Виноградов Михаил  
**Группа:** М05-513б  
**ОС:** macOS (Darwin 21.6.0)

---

## Цель работы

Данная лабораторная работа посвящена изучению nmap и как с ним работать. Эта лабораторная работа послужит подпоркой для старта в выявлении и определении уязвимостей на уровне сканера портов, что бы освоить базовые методы сканирования.

---

## Структура каталога `lab03`

```bash
lab03
├── README.md
├── exmp_targets.txt
├── nmapres.txt
├── nmapres_new.txt
├── nmapres_new.xml
└── nmapres_new.html
```

---

## Ход выполнения

### 1) Методы сканирования и назначение

- `nmap <host>` - базовый TCP scan top-1000 портов, быстрый обзор открытых сервисов.
- `-sC` - запуск стандартных NSE-скриптов для сервисов (дополнительные проверки и баннеры).
- `-p-` - сканирование всех TCP портов `1-65535`.
- `-sV` - определение версии сервиса на найденном порту.
- `-O` - попытка определения ОС по TCP/IP fingerprint (обычно требует root).
- `-A` - агрессивный режим (`-O`, `-sV`, `-sC`, traceroute), шумный, но информативный.
- `-sn` - ping scan, поиск доступных хостов без сканирования портов.
- `-Pn` - считать хост доступным даже если ICMP/ping фильтруется.
- `--packet-trace` - показать обмен пакетами для диагностики.
- `-iL <file>` - сканировать список целей из файла.
- `--script vuln` - NSE-проверки на известные уязвимости.

### 2) Базовые и целевые сканирования

```bash
$ nmap localhost
PORT     STATE SERVICE
7070/tcp open  realserver
```
Базовый скан локального хоста показал открытый `7070/tcp`.

```bash
$ nmap -sC localhost
PORT     STATE SERVICE
7070/tcp open  realserver
| ssl-cert: Subject: commonName=AnyDesk Client
```
`-sC` добавил данные скриптов, в том числе TLS-сертификат сервиса.

```bash
$ nmap -p- localhost
PORT      STATE SERVICE
7070/tcp  open  realserver
7071/tcp  open  iwg1
59123/tcp open  unknown
```
Полный диапазон портов выявил дополнительные открытые порты.

```bash
$ nmap -O localhost
TCP/IP fingerprinting (for OS scan) requires root privileges.
```
Определение ОС без `sudo` недоступно - это ожидаемое ограничение.

```bash
$ nmap -p 80 localhost
80/tcp closed http

$ nmap -p 443 localhost
443/tcp closed https

$ nmap -p 8443 localhost
8443/tcp closed https-alt
```
Проверены типичные web-порты, в текущем окружении закрыты.

```bash
$ nmap -p "*" localhost
PORT     STATE SERVICE
7070/tcp open  realserver
7071/tcp open  iwg1
```
Шаблон порта сработал как расширенный отбор; сервисы обнаружены.

```bash
$ nmap -sV -p 22,8080 localhost
22/tcp   closed ssh
8080/tcp closed http-proxy
```
На локальном хосте `ssh` и `8080` закрыты.

### 3) Сканирование сети и интерфейсов

```bash
$ nmap --iflist
en0     192.168.1.65/24 ...
```
`--iflist` показывает интерфейсы и маршруты, видимые `nmap`.

```bash
$ ifconfig en0 | awk '/inet / {print $2}'
192.168.1.65
```
Определен IP активного интерфейса `en0`.

```bash
$ nmap -sn 192.168.1.0/24
Nmap done: 256 IP addresses (4 hosts up) scanned in 33.85 seconds
```
`-sn` выявил доступные хосты в локальной подсети.

```bash
$ nmap --open 192.168.1.1
Note: Host seems down. If it is really up, but blocking our ping probes, try -Pn
```
Без `-Pn` часть устройств может выглядеть «недоступной» из-за фильтрации ping.

```bash
$ nmap --packet-trace 192.168.1.1
CONN ... Note: Host seems down ...
```
Пакетный трейc показал попытки соединений, но хост не подтвердил доступность.

### 4) Внешняя цель и список целей

```bash
$ nmap -Pn scanme.nmap.org
PORT      STATE SERVICE
22/tcp    open  ssh
80/tcp    open  http
9929/tcp  open  nping-echo
31337/tcp open  Elite
```
`-Pn` позволил корректно просканировать тестовый публичный хост.

```bash
$ nmap --packet-trace --max-retries 1 --host-timeout 20s scanme.nmap.org
Host is up ...
Skipping host ... due to host timeout
```
Трейс выполнен в ограниченном режиме (`host-timeout`) для контроля времени.

```bash
$ nmap -iL exmp_targets_safe.txt
Nmap done: 2 IP addresses (1 host up)
```
Сканирование списка целей из файла выполнено успешно.

```bash
$ nmap -A --max-retries 1 --host-timeout 20s -iL exmp_targets_safe.txt
PORT     STATE SERVICE         VERSION
7070/tcp open  ssl/realserver?
```
Агрессивный скан показал сервис/версию и данные сертификата.

### 5) NSE-скрипты уязвимостей и сохранение результата

```bash
$ nmap --script=vuln localhost -vv
PORT     STATE SERVICE
7070/tcp open  realserver
```
Запущены `vuln`-скрипты. Явных срабатываний `VULNERABLE` для локального сервиса не найдено.

```bash
$ nmap -sV --script vuln -oN nmapres_new.txt localhost
```
Результат сохранен в `nmapres_new.txt`.

Проверка индикатора уязвимостей:

```bash
$ rg "VULNERABLE" nmapres_new.txt
```
Совпадений нет, в отчете зафиксировано отсутствие подтвержденных уязвимостей на сканируемых портах localhost.

### 6) Экспорт XML и конвертация в HTML

```bash
$ nmap -sV -p 22,80,443,8080 --script vuln -oN nmapres_new.txt -oX nmapres_new.xml localhost
```
Результаты сохранены в текстовом и XML формате.

```bash
$ xsltproc nmapres_new.xml -o nmapres_new.html
```
XML конвертирован в HTML-отчет.

### 7) Перенос результата и защита файлов

```bash
$ cp nmapres_new.txt nmapres.txt
$ chmod 600 nmapres.txt
$ ls -la nmapres.txt
-rw------- ... nmapres.txt
```
Файл `nmapres.txt` защищен: чтение/запись разрешены только владельцу.

`nmapres.txt` содержит карту открытых портов и сервисов. Если файл попадет к злоумышленнику, это сокращает время разведки и ускоряет подготовку атак (подбор эксплойтов по версиям, таргетинг уязвимых сервисов).

### 8) Исключение результатов сканирования из Git

```bash
$ echo "nmapres*.txt" > .gitignore
```
Текстовые результаты сканирования исключены из публикации.

---

## Результаты

- Выполнены ключевые команды лабораторной, включая локальное и внешнее сканирование.
- Собраны и сохранены отчеты в форматах `txt`, `xml`, `html`.
- Результаты перенесены в `nmapres.txt` и защищены правами `600`.
- Добавлен `.gitignore` для защиты сканов от случайного попадания в публичный репозиторий.

## Выводы

Лабораторная закрепила практические навыки разведки сети с помощью `nmap` и интерпретации результатов сканирования.  
Показано, что набор обнаруживаемых открытых портов существенно зависит от режима запуска (`default`, `-sC`, `-p-`, `-A`, `-Pn`).  
Отдельно подтверждена необходимость контроля доступа к файлам с результатами сканирования, так как это чувствительная информация о поверхности атаки.  
