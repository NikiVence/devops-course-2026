# Конфигурация учебного сервера

Студент: Алиев Никита Денисович, ЭФБО-01-24.

## 1. Параметры виртуальной машины

VirtualBox, имя VM `devops`. Ubuntu Server 24.04.5 LTS, x86_64.
Память 2048 МБ, 2 виртуальных процессора. Диск VDI около 25 ГБ.
Поле типа ОС в VirtualBox содержит Ubuntu 24.10, но установленная ОС проверена через `/etc/os-release`: Ubuntu 24.04.5 LTS.

## 2. Сетевые интерфейсы

- `enp0s3`: NAT, DHCP, `10.0.2.15/24`, выход в интернет.
- `enp0s8`: Host-only, DHCP, `192.168.56.101/24`, доступ с Windows.
- Второй адаптер включён файлом `/etc/netplan/60-host-only.yaml` с правами 600. Для него заданы `dhcp4: true`, `dhcp4-overrides: {use-routes: false, use-dns: false}`.
- Проверка: `ip -brief -4 address`.

## 3. Проброс портов и клиент SSH

Правило VirtualBox `ssh`: TCP, `127.0.0.1:2222` хоста → порт `2222` гостя. До hardening порт гостя был 22.
На Windows файл `%USERPROFILE%/.ssh/config` содержит:

```sshconfig
Host devops
    HostName 127.0.0.1
    Port 2222
    User devops
    IdentityFile ~/.ssh/devops_vm
    IdentitiesOnly yes
```

Подключение: `ssh devops`. Ключ Ed25519 сформирован на Windows. Закрытый ключ остаётся на Windows; в репозиторий ключи не добавляются.
Для проверки имени в Windows требуется запись `192.168.56.101 devops.local` в `C:/Windows/System32/drivers/etc/hosts`.

## 4. Учётные записи

Пользователь `devops` (UID 1000) создан при установке Ubuntu, входит в группу `sudo`. Поэтому повторное создание пользователя из методички не выполнялось.
Ключ установлен в `/home/devops/.ssh/authorized_keys`. Права каталога `.ssh` — 700, файла — 600; владелец devops.

## 5. Служба SSH и порядок восстановления

Резервная копия основного файла: `/etc/ssh/sshd_config.backup`.
Файл `/etc/ssh/sshd_config.d/99-hardening.conf`:

```text
Port 2222
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
PermitEmptyPasswords no
MaxAuthTries 3
LoginGraceTime 30
AllowUsers devops
X11Forwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
```

После отката на `01-clean-install` ключ ещё не установлен: первоначальный вход выполняется по паролю на `ssh -p 2222 devops@127.0.0.1`, проброс при этом должен указывать на порт гостя 22. Установить открытый ключ из Windows, выставить 700/600 и проверить вход по ключу до запрета паролей. Не заменять и не генерировать повторно уже имеющийся закрытый ключ Windows.

Создать файл настроек выше. Проверить конфликтующие директивы в основном файле и каталоге drop-in. Выполнить `sudo sshd -t` и `sudo sshd -T`. Не закрывая рабочую сессию, выполнить:

```bash
sudo systemctl disable --now ssh.socket
sudo systemctl enable --now ssh.service
sudo systemctl restart ssh.service
sudo ss -tlnp | grep sshd
```

Изменить гостевой порт проброса с 22 на 2222. В отдельной сессии проверить `ssh devops`, отказ `ssh -l root devops` и отказ `ssh -o PubkeyAuthentication=no devops`. Только после успешного входа по ключу закрывать исходную сессию.

## 6. Межсетевой экран и имя узла

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 2222/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo ufw limit 2222/tcp
sudo ufw logging on
sudo ufw status verbose
```

Разрешение SSH обязательно создаётся до включения UFW. Итог: входящие deny, исходящие allow; 2222/tcp LIMIT, 80/tcp и 443/tcp ALLOW для IPv4/IPv6.

Имя узла: `sudo hostnamectl set-hostname devops.local`. В `/etc/hosts` строка `127.0.1.1 devops.local devops`. Проверка: `hostname -f`.
Аудит: `sudo scripts/audit.sh`. Для полного успеха необходим код 0. Отрицательная проверка меняет MaxAuthTries на 10 в файле, проверяет код 1 и возвращает значение 3; служба при этом не перезагружается с ослабленной настройкой.

## 7. Снимки состояния

- `01-clean-install`: обновлённая Ubuntu, OpenSSH и два настроенных адаптера, до ключевой аутентификации.
- `02-keys-configured`: после установки ключа и проверки доступа по ключу.
- `03-ssh-hardened`: после переноса SSH на 2222 и запрета root/паролей, до включения UFW.

Снимки 02 и 03 созданы при выключенной VM. Попытка live snapshot зависла; операция штатно отменена через API, после сбоя состояния VirtualBox понадобилось выключить и запустить VM. Дальнейшие снимки делались только после выключения.
