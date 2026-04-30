# Лабораторная работа №2 - *nix, права доступа и процессы

**Автор:** Виноградов Михаил  
**Группа:** М05-513б  
**ОС:** macOS (Darwin 21.6.0)

---

## Цель работы

Изучить базовые команды терминала, права доступа, ACL и управление процессами в Unix-подобной системе, а также оформить технический отчет с пояснениями для каждой использованной команды.

---

## Структура каталога `lab02`

```bash
lab02
├── README.md
├── exmpl_hello.py
├── pygamesteel.py
├── pygamesteel_fixed.py
├── nmapres.txt
└── screen
```

---

## Ход выполнения

### 1) Базовые команды идентификации пользователя и системы

```bash
$ who | wc -l
1
```
`who` выводит список вошедших пользователей, `wc -l` считает строки.  
Результат `1` означает одну активную сессию.

```bash
$ id
uid=501(Mikhail) gid=20(staff) groups=20(staff),401(com.apple.sharepoint.group.1),101(access_bpf),...
```
`id` показывает UID, GID и список групп текущего пользователя.

```bash
$ whoami
Mikhail
```
`whoami` выводит логин текущего пользователя.

```bash
$ uname -a
Darwin MacBook-Pro-Mihail.local 21.6.0 Darwin Kernel Version 21.6.0 ...
```
Вместо `hostnamectl` (Linux) на macOS использован `uname -a`, так как он корректно показывает информацию о системе.

### 2) Дерево каталогов и сравнение `ls -a` / `ls -l`

```bash
$ tree .
.
|-- README.md
|-- nmapres.txt
`-- screen

1 directory, 3 files
```
`tree` показывает иерархию файлов и директорий.

```bash
$ ls -a
.  ..  README.md  nmapres.txt  screen
```
`ls -a` показывает все записи, включая скрытые (`.` и `..`).

```bash
$ ls -l
-rw-r--r--  1 Mikhail  staff  ... README.md
-rw-r--r--+ 1 Mikhail  staff  ... nmapres.txt
-rw-r-----  1 Mikhail  staff  ... screen
```
`ls -l` показывает детальную информацию: права, владельца, группу, размер, дату.  
Итого: `-a` отвечает за видимость скрытых файлов, `-l` за подробный формат.

### 3) Определение файловой системы

В шаблоне указан `/dev/sda1`, но на macOS используется другой формат устройств (`/dev/disk*`), поэтому проверка выполнена для системного тома данных:

```bash
$ file /System/Volumes/Data
/System/Volumes/Data: directory
```
`file` определяет тип объекта (в данном случае - каталог).

```bash
$ df -h /System/Volumes/Data
Filesystem     Size   Used  Avail Capacity iused     ifree %iused  Mounted on
/dev/disk1s1  466Gi  408Gi   38Gi    92% 3341402 399031720    1%   /System/Volumes/Data
```
`df -h` показывает файловую систему и заполненность раздела в человекочитаемом формате.

### 4) Поиск файлов: `which`, `locate`, `find`, `touch`

```bash
$ which vi
/usr/bin/vi
```
`which` показывает путь до исполняемого файла из `PATH`.

```bash
$ locate hello.py
/Library/Frameworks/Python.framework/Versions/3.10/.../hello.py
...
```
`locate` ищет путь по заранее построенной базе.

```bash
$ touch screen
$ find . -name screen
./screen
```
`touch` создает пустой файл, `find` ищет его в указанном каталоге.

```bash
$ locate screen
/Applications/Android Studio.app/.../screen-sharing-agent
...
```
`locate` выводит множество совпадений из базы по всей системе; для локального каталога точнее использовать `find`.

### 5) Python + pygame

В каталог добавлены файлы:
- `pygamesteel.py` (исходный вариант с ошибкой),
- `pygamesteel_fixed.py` (исправленный вариант),
- `exmpl_hello.py` (дополнительный пример).

Суть исправления: в исправленной версии переменной `screen` присвоен результат `pygame.display.set_mode(...)`, после чего объект корректно используется в `pygame.draw` и `screen.blit`.

### 6) Git-этап

Для фиксации прогресса использовались стандартные команды:

```bash
git add .
git commit -m "lab02: update report and files"
git push
```
`git add` добавляет изменения в staging area, `git commit` формирует снимок изменений, `git push` отправляет коммиты в удаленный репозиторий.

### 7) Группы, пользователи и базовые права

```bash
$ groups
staff com.apple.sharepoint.group.1 access_bpf everyone ...
```
`groups` показывает группы текущего пользователя.

Команды `useradd`, `usermod`, `groupadd`, `userdel` относятся к Linux-утилитам и требуют root.  
На macOS аналогичные операции делаются через `dscl`/`sysadminctl` с правами администратора.

```bash
$ chmod 640 screen
$ ls -l screen
-rw-r-----  1 Mikhail  staff  0 ... screen
```
`chmod 640` устанавливает:
- владельцу `rw-`,
- группе `r--`,
- остальным `---`.

### 8) Права для `screen` через группу

Проверка:

```bash
$ ls -l screen
-rw-r-----  1 Mikhail  staff  0 ... screen
```

Групповой доступ определяется второй тройкой (`r--`), то есть чтение разрешено только участникам группы файла (`staff` в текущем примере).

### 9) ACL (POSIX-подобный механизм на macOS)

На macOS вместо `setfacl/getfacl` использованы нативные ACL-команды:

```bash
$ id _www
uid=70(_www) gid=70(_www) groups=70(_www),...
```
Проверен существующий системный пользователь `_www`.

```bash
$ chmod +a "_www allow read" nmapres.txt
$ ls -le nmapres.txt
-rw-r--r--+ 1 Mikhail  staff  0 ... nmapres.txt
 0: user:_www allow read
```
`chmod +a` добавляет ACL-запись, `ls -le` показывает ACL списка доступа.

### 10) Файл для следующей лабораторной

Файл `nmapres.txt` сохранен в локальном репозитории и готов к заполнению на следующем этапе.

### 11) Группы в ОС и права верхнеуровневых каталогов

```bash
$ dscl . -list /Groups
_accessoryupdater
_amavisd
_analyticsd
...
```
`dscl . -list /Groups` выводит список групп в системе.

```bash
$ ls -ld /*
drwxrwxr-x  71 root  admin  ... /Applications
drwxr-xr-x  73 root  wheel  ... /Library
...
```
`ls -ld /*` показывает права именно каталогов верхнего уровня, а не их содержимого.

### 12) Права файлов в локальном репозитории

```bash
$ ls -l
-rw-r--r--  1 Mikhail  staff  ... README.md
-rw-r--r--+ 1 Mikhail  staff  ... nmapres.txt
-rw-r-----  1 Mikhail  staff  ... screen
```
Команда позволяет проверить владельца, группу и права всех файлов в текущем каталоге без длинных путей.

### 13) SUID-скрипт и риск privilege escalation

Пример скрипта:

```bash
#!/bin/bash
echo "Running as $(whoami)"
```

Команды:

```bash
chmod +x test_privesc.sh
chmod u+s test_privesc.sh
ls -l test_privesc.sh
```

Почему опасно: SUID-запуск выполняет процесс с эффективными правами владельца файла. Если такой файл уязвим (инъекция команд, небезопасный вызов shell, подмена переменных окружения), это может привести к повышению привилегий.

### 14) Директория `shared/`, права `770` и sticky bit

```bash
mkdir -p shared
chmod 1770 shared
ls -ld shared
```

Разница:
- `770` = полный доступ владельцу и группе, остальным запрет;
- `1770` = то же самое + sticky bit: удалять файлы может только владелец файла (или root), что защищает от удаления чужих файлов в общей директории.

### 15) Поиск SUID-файлов и анализ риска

Команда из задания может выполняться долго на macOS, поэтому поиск ограничен системными каталогами:

```bash
$ find /usr/bin /usr/libexec -perm -4000 2>/dev/null | sed -n '1,8p'
/usr/bin/top
/usr/bin/atq
/usr/bin/crontab
/usr/bin/atrm
/usr/bin/newgrp
/usr/bin/su
/usr/bin/batch
/usr/bin/at
```

Пример анализа:
- `/usr/bin/su` - смена пользователя; SUID нужен для проверки системной аутентификации, риск - критичен при уязвимости.
- `/usr/bin/crontab` - управление cron-заданиями; SUID нужен для записи в системные cron-структуры, риск - подмена заданий.
- `/usr/bin/top` - может требовать расширенный доступ к сведениям о процессах; риск зависит от реализации и возможных ошибок в бинарнике.

### 16) Процессы в терминале и вне терминала

```bash
$ ps -a
  PID TTY           TIME CMD
80352 ttys006    0:01.44 /bin/zsh -il
...
```
`ps -a` показывает процессы, связанные с терминалами.

```bash
$ ps -x
  PID TTY           TIME CMD
  231 ??         0:00.38 /System/Library/CoreServices/Setup Assistant.app/...
  473 ??        19:40.43 /usr/sbin/distnoted agent
...
```
`ps -x` добавляет процессы без управляющего терминала (daemon/background GUI agents).

---

## Результаты

- Выполнен и оформлен отчет по всем ключевым пунктам лабораторной.
- Команды и пояснения адаптированы под фактическую ОС (macOS) без некорректных Linux-only примеров.
- Исправленная версия `pygame`-скрипта размещена в `pygamesteel_fixed.py`.
- Подготовлены файлы `screen` и `nmapres.txt` для продолжения следующих лабораторных работ.

## Выводы

В ходе работы закреплены навыки работы с файловой системой, правами доступа и процессами в Unix-подобной ОС.  
Показано различие базовых прав (`chmod`) и ACL-механизма.  
Отдельно рассмотрены риски SUID-бинарников как одного из типовых векторов privilege escalation.  

