<div align="center">
 
# 🖥️ RuDesktop XWayland Setup
 
**Запускайте RuDesktop через XWayland одной командой, не покидая Wayland.**
 
<br>
 
![Shell](https://img.shields.io/badge/Shell-Bash-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white)
![systemd](https://img.shields.io/badge/systemd-user%20services-FF6600?style=for-the-badge&logo=linux&logoColor=white)
![Wayland](https://img.shields.io/badge/Wayland-XWayland-FFBC00?style=for-the-badge&logo=wayland&logoColor=black)
![GNOME](https://img.shields.io/badge/GNOME-supported-4A86CF?style=for-the-badge&logo=gnome&logoColor=white)
![License](https://img.shields.io/badge/License-GPL--2.0-blue?style=for-the-badge)
 
<br>
 
[Возможности](#-возможности) •
[Быстрый старт](#-быстрый-старт) •
[Что меняется](#-что-меняет-скрипт) •
[Проверка](#-проверка) •
[Удаление](#-удаление) •
[FAQ](#-faq)
 
</div>
 
---
 
## ✨ Возможности
 
| | Что умеет скрипт |
|:-:|---|
| 🪟 | Принудительно запускает RuDesktop через **XWayland** |
| ⚙️ | Настраивает службы `rudesktop-user.service` и `rudesktop-tray.service` |
| 🚀 | Создаёт пользовательский ярлык, не трогая системный |
| 🎨 | Задаёт `GDK_BACKEND=x11` для GTK и `QT_QPA_PLATFORM=xcb` для Qt |
| ♻️ | Перезапускает службы **только если что-то изменилось** |
| 💾 | Делает резервные копии изменяемых файлов (последние 3) |
| 🧹 | Умеет полностью откатить изменения (`--uninstall`) |
| 🔁 | Идемпотентен: повторный запуск ничего не ломает |
 
> [!NOTE]
> RuDesktop построен на GTK3, поэтому реально работает `GDK_BACKEND=x11`.
> Переменная для Qt добавлена на будущее и для совместимости.
 
---
 
## 🧩 Как это работает
 
GNOME по умолчанию использует Wayland. **XWayland** позволяет приложениям, рассчитанным на X11, работать внутри Wayland-сессии. Скрипт задаёт нужные переменные окружения для процессов RuDesktop, и приложение использует X11-бэкенд. Переключать всю сессию на Xorg при этом не нужно.
 
```mermaid
flowchart LR
    A[Скрипт] --> B[drop-in для<br/>rudesktop-user]
    A --> C[drop-in для<br/>rudesktop-tray]
    A --> D[Пользовательский<br/>ярлык]
    B --> E[GDK_BACKEND=x11<br/>QT_QPA_PLATFORM=xcb]
    C --> E
    D --> E
    E --> F[RuDesktop<br/>через XWayland]
```
 
| Технология | Переменная | Назначение |
|---|---|---|
| **GTK** | `GDK_BACKEND=x11` | Запуск GTK-приложений через XWayland |
| **Qt** | `QT_QPA_PLATFORM=xcb` | Запуск Qt-приложений через XWayland |
| **systemd** | user services | Управление службами RuDesktop |
| **XWayland** | слой совместимости | Работа X11-приложений в Wayland |
 
---
 
## 📋 Требования
 
- 🐧 Linux с графической средой **GNOME** (подойдёт и другая Wayland-среда)
- 🌊 Сеанс **Wayland**
- 🪟 Установленный **XWayland**
- 📦 Установленный **RuDesktop**
- ⚙️ **systemd** с пользовательскими службами
- 🐚 **Bash**
 
---
 
## 🚀 Быстрый старт
 
**1.** Клонируйте репозиторий:
 
```bash
git clone https://github.com/USERNAME/rudesktop-xwayland-setup.git
cd rudesktop-xwayland-setup
```
 
**2.** Сделайте скрипт исполняемым:
 
```bash
chmod +x setup-rudesktop-xwayland.sh
```
 
**3.** Запустите:
 
```bash
./setup-rudesktop-xwayland.sh
```
 
> [!IMPORTANT]
> Запускайте скрипт **от обычного пользователя** из активного графического сеанса. `sudo` не нужен.
 
> [!WARNING]
> Перезапуск служб может **оборвать активную удалённую сессию**. Скрипт спросит подтверждение. Чтобы пропустить вопрос, добавьте `--yes`, а чтобы не перезапускать службы, добавьте `--no-restart`.
 
### 🎛️ Параметры
 
| Параметр | Описание |
|---|---|
| `--no-restart` | Применить настройки, но не перезапускать службы |
| `-y`, `--yes` | Не спрашивать подтверждение перед перезапуском |
| `--uninstall` | Удалить drop-in'ы и пользовательский ярлык |
| `-h`, `--help` | Показать справку |
 
---
 
## 🛠️ Что меняет скрипт
 
Создаются файлы только в домашнем каталоге пользователя:
 
```text
~/.config/
└── systemd/
    └── user/
        ├── rudesktop-user.service.d/
        │   └── override.conf
        └── rudesktop-tray.service.d/
            └── override.conf
 
~/.local/share/
└── applications/
    └── rudesktop.desktop
```
 
### 📄 Содержимое `override.conf`
 
```ini
[Service]
Environment=GDK_BACKEND=x11
Environment=QT_QPA_PLATFORM=xcb
```
 
### 🔗 Ярлык приложения
 
Пользовательский `rudesktop.desktop` перекрывает системный из `/usr/share/applications/`. Он создаётся на основе системного: меняется только команда запуска, а локализации и обработчик ссылок `rudesktop://` сохраняются.
 
```ini
Exec=env GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb /usr/bin/rudesktop %u
```
 
### ⚡ Применение настроек
 
```bash
systemctl --user daemon-reload
systemctl --user try-restart rudesktop-user.service
systemctl --user try-restart rudesktop-tray.service
```
 
---
 
## 🔍 Проверка
 
**Переменные окружения запущенного процесса** (то, что служба получила на самом деле):
 
```bash
pid=$(systemctl --user show -p MainPID --value rudesktop-user.service)
tr '\0' '\n' < /proc/$pid/environ | grep -E '^(GDK_BACKEND|QT_QPA_PLATFORM)='
```
 
Ожидаемый результат:
 
```text
GDK_BACKEND=x11
QT_QPA_PLATFORM=xcb
```
 
**Окно RuDesktop среди X11-клиентов:**
 
```bash
xlsclients -l
```
 
В списке должна быть запись примерно такого вида:
 
```text
Name:  rudesktop
Command:  rudesktop
Instance/Class:  rudesktop/Rudesktop
```
 
> [!TIP]
> `xlsclients` входит в пакет `x11-utils` (Debian/Ubuntu) или `xorg-xlsclients` (Arch, Fedora).
 
---
 
## 🧹 Удаление
 
```bash
./setup-rudesktop-xwayland.sh --uninstall
```
 
Скрипт удалит drop-in'ы и пользовательский ярлык, а затем перечитает конфигурацию systemd. Резервные копии `*.bak.*` остаются на месте, их можно удалить вручную.
 
---
 
## ❓ FAQ
 
<details>
<summary><b>Служба не запускается после настройки</b></summary>
 
<br>
 
Скорее всего, в окружении `systemd --user` нет `DISPLAY`. Проверьте:
 
```bash
systemctl --user show-environment | grep -E '^(DISPLAY|XAUTHORITY)='
```
 
Если пусто, выполните из графического терминала:
 
```bash
systemctl --user import-environment DISPLAY XAUTHORITY
```
 
Скрипт делает это сам, если `DISPLAY` задан в текущей оболочке.
 
</details>
 
<details>
<summary><b>Иконка в панели не группируется с окном</b></summary>
 
<br>
 
Проверьте реальный класс окна: выполните `xprop WM_CLASS` и кликните по окну RuDesktop. Значение должно совпадать с `StartupWMClass` в ярлыке.
 
</details>
 
<details>
<summary><b>Скрипт запущен, а приложение всё ещё в Wayland</b></summary>
 
<br>
 
Запускайте RuDesktop через **пользовательский** ярлык из меню приложений или через службу. Запуск из терминала командой `rudesktop` не применит настройки, пока вы не добавите переменные вручную:
 
```bash
GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb rudesktop
```
 
</details>
 
<details>
<summary><b>Нужно ли переключаться на Xorg?</b></summary>
 
<br>
 
Нет. Остальная сессия остаётся на Wayland, а XWayland используется только для процессов RuDesktop.
 
</details>
 
---
 
## 📜 Лицензия
 
Проект распространяется под лицензией **GNU General Public License v2.0 (GPL-2.0)**.
Вы можете свободно использовать, изучать, изменять и распространять программу на условиях лицензии.
Полный текст находится в файле [`LICENSE`](LICENSE).
 
---
 
<div align="center">
 
**RuDesktop XWayland Setup**
 
*Для тех, кто любит Wayland, но нуждается в совместимости с X11.*
 
</div>
 
