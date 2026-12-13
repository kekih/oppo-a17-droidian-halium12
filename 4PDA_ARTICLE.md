# Порт нативного Linux (Droidian / Halium 12) на Oppo A17 (CPH2477, MT6765G) + настройка RDP и оптимизация

Материал подготовлен для публикации темы/статьи на 4PDA. В статье собрано всё: характеристики железа, процесс портирования с нуля (патчи ядра, GPU, тачскрина, подсветки, initrd, Wi-Fi), готовая инструкция по установке на microSD, расширение памяти (rootfs + внутренние 47.5 ГБ eMMC `userdata`), настройка рабочего стола по RDP (`xrdp` + XFCE4) и оптимизация производительности.

> **Дисклеймер:** Все действия выполняются на свой страх и риск. Перед любыми прошивками обязательно сделайте полный бэкап разделов устройства (особенно `nvram`, `nvdata`, `nvcfg`, `proinfo`, `persist`, `seccfg`, `boot_b`, `dtbo_b`, `vbmeta_b`, `lk_b`, `preloader_b`). При установке описанным способом `rootfs` размещается на **microSD-карте** (при желании внутренний `userdata` Android не затрагивается до момента отдельного форматирования).

---

## 1. Характеристики устройства и статус порта

### Целевое устройство
| Параметр | Значение |
|---|---|
| **Модель** | Oppo A17 (`CPH2477`, `ossi`, `k65v1_64_bsp`, `prjname=22263`) |
| **SoC / CPU** | MediaTek **MT6765G** (8× ARM Cortex-A53, `aarch64`: `policy0` 900–2301 МГц, `policy4` 400–1800 МГц) |
| **RAM** | 4 ГБ (`3 887 492 kB` / ~3.71 GiB в Linux) |
| **Память (eMMC)** | `mmcblk0` ~58.2 GiB (`super` ~9.5 GiB с динамическими разделами, `userdata` ~47.5 GiB) |
| **GPU** | PowerVR Rogue **GE8320** (`13000000.mfg_doma`, `/dev/dri/card0`, `/dev/dri/renderD128`) |
| **Дисплей (LCM)** | `oplus22261_ili9883c_hlt_hdp_dsi_vdo_lcm`, `720×1612`, bias `LCD_BIAS_SM5109` / `OCP2130` |
| **Тачскрин** | `gt1151` (`i2c 0-0014`, `oplus_touchscreen`) |
| **Wi-Fi / BT** | MediaTek **MT6631 (`connac1x`)** (`wmt_drv.ko`, `wlan_drv_gen4m.ko`, `bt_drv_connac1x.ko`) |
| **База вендора** | Android 12 (ColorOS V12.1, SDK 31, A/B + Dynamic Partitions, слот `_b`) |
| **База Linux** | **Halium 12 + Droidian (API 32, Debian `arm64`, Phosh + LXC `android`)**, ядро `4.19.191+` |

### Что работает / Нюансы
* **Работает:**
  * Загрузка ядра `4.19.191+` + LXC-контейнера `android` (`/vendor` и `/odm` из `super`) с rootfs на microSD;
  * Вся оперативная память **4 ГБ** (убран лимит `mem=3072M`);
  * Аппаратное ускорение GPU **PowerVR GE8320** (`Driver Status: OK`, `Firmware Status: OK`, `HWR Event Count: 0`, OpenCL/GLES работают);
  * Дисплей, кнопка питания и восстановление подсветки после засыпания экрана;
  * Тачскрин (`touchpanel`, свайпы и нажатия в Phosh/`libinput`);
  * **Wi-Fi (`wlan0`)**, **USB RNDIS** (`10.15.19.82`), **SSH**;
  * Масштабирование экрана Phosh (`1.75` + `scale-to-fit`) и терминал `kgx`;
  * Использование внутренних **47 ГБ (`userdata` -> `/mnt/internal`)** в Linux;
  * Подключение с Windows по **RDP (`mstsc.exe`)** к лёгкому рабочему столу **XFCE4** (`xrdp` + `xorgxrdp`).
* **Нюансы / Не настраивалось:**
  * **Мобильная сеть / звонки (`ofono`):** на текущем этапе не настраивались (не требовалось при портировании).
  * **Артефакты GTK4 при `GSK_RENDERER=gl`:** на PowerVR `GE8320` в GTK4-приложениях при `gl`-рендерере пропадал вводимый текст в `gnome-console` (`kgx`) и появлялись полоски при скролле в `Настройках` (`gnome-control-center`). Исправление — перевод GTK4 на `GSK_RENDERER=cairo` (после применения нужен перезапуск Phosh или перезагрузка телефона, чтобы все фоновые/оболочечные процессы подхватили переменную; если на дробном скейле `1.75` полоски всё ещё заметны, стоит также проверить целое деление `scale = 1.8` в `/etc/phosh/phoc.ini`).
  * **`load average` ~14 в простое:** особенность вендорного ядра MTK — 13 системных kthread-потоков (`fb_flush`, `disp_check`, `hang_detect`, `ccci_poll1` и т.д.) постоянно спят через `msleep()` в состоянии `D` (`TASK_UNINTERRUPTIBLE`). Реальная загрузка CPU при простое около 0–1%.
  * **Почему нельзя так же поставить Windows 10/11 ARM64:** схема Halium/Droidian работает за счёт переиспользования проприетарных Android-драйверов через `libhybris` и LXC внутри Linux-ядра. У MT6765G нет UEFI/ACPI и Windows WDDM/NDIS/HAL-драйверов, поэтому нативную Windows так портировать нельзя — альтернативой выступает подключение с ПК по RDP или эмуляция (`Wine`/`Box64`/`QEMU`).

---

## 2. Как делался порт с нуля (техническая часть для разработчиков)

### 2.1. Бэкап и сбор информации об устройстве (через ADB + root, без `mtkclient`)
Перед экспериментами с устройства с root-правами (Magisk) через `adb shell` + `su` были сняты:
1. **Дампы системы (`device_dumps/`):** `/proc/config.gz`, `/sys/firmware/fdt` (`225 116` байт), `getprop`, `lpdump`, `dmesg`, `lsmod`, `vintf_manifest.xml`, список разделов `/dev/block/by-name/*`.
2. **Полный бэкап 58 разделов (`backups/`):** сняты через `dd` с проверкой SHA-256 (`SHA256SUMS.txt`, ~1.3 ГБ, без гигантских `super` и `userdata`), включая `boot_a/b`, `dtbo_a/b`, `vbmeta*_a/b`, `vendor_boot_a/b`, `preloader_a/b` (`mmcblk0boot0/1`), `lk_a/b`, `nvram`, `nvdata`, `nvcfg`, `proinfo`, `persist`, `seccfg`, `gpt_primary_1m.bin`.

Параметры заголовка рабочего `boot_b.img` (критично для `mkbootimg`):
* `header_version = 2`, `pagesize = 2048`
* `base = 0x00000000`, `kernel_offset = 0x40080000`, `ramdisk_offset = 0x51b00000`
* `tags_offset = 0x47880000`, `dtb_offset = 0x47880000`
* `os_version = 12.0.0`, `os_patch_level = 2025-03`
* Базовый cmdline: `bootopt=64S3,32N2,64N2 buildvariant=user` (`vendor_boot_b` на этом аппарате забит нулями — весь `ramdisk` лежит в `boot_b`, а DTB-секция взята из `boot_b`).

### 2.2. Исходники ядра, тулчейн и конфиг Halium 12
* **Репозиторий ядра:** `https://github.com/oppo-source/android_kernel_oppo_mt6765.git`, ветка `oppo/mt6765_s_12.1.1_a17` (commit `c34a063016287f695f5476f1bfce3606bae87762`).
* **Тулчейн:** AOSP Clang `11.0.1` (`r383902`) + LLD (`ARCH=arm64 CC=clang LD=ld.lld CROSS_COMPILE=aarch64-linux-gnu- LLVM=1 LLVM_IAS=1`).
* **Конфиг (`halium12_oppo_a17.config`) поверх стокового `/proc/config.gz`:**
  * Для `systemd` / LXC / AppArmor включены: `CONFIG_IPC_NS`, `CONFIG_USER_NS`, `CONFIG_CGROUP_DEVICE`, `CONFIG_CGROUP_PIDS`, `CONFIG_DEVTMPFS`, `CONFIG_DEVTMPFS_MOUNT`, `CONFIG_FHANDLE`, `CONFIG_SYSVIPC`, `CONFIG_POSIX_MQUEUE`, `CONFIG_AUTOFS4_FS`, `CONFIG_BINFMT_MISC`, `CONFIG_VT`, `CONFIG_VT_CONSOLE`, `CONFIG_DNOTIFY`, `CONFIG_FANOTIFY`, `CONFIG_FANOTIFY_ACCESS_PERMISSIONS`, `CONFIG_SQUASHFS`, `CONFIG_SQUASHFS_XZ`, `CONFIG_NF_TABLES`, `CONFIG_SECURITYFS`, `CONFIG_SECURITY_PATH`, `CONFIG_SECURITY_APPARMOR`, `CONFIG_DEFAULT_SECURITY_APPARMOR`, `CONFIG_DEFAULT_SECURITY="apparmor"`, `CONFIG_SECURITY_SELINUX_BOOTPARAM=y`, `CONFIG_SECURITY_SELINUX_BOOTPARAM_VALUE=0`, `CONFIG_SECURITY_SELINUX_DISABLE=y`, `CONFIG_PSTORE_PMSG`, а также `CONFIG_MODULE_FORCE_LOAD=y` (для загрузки вендорных `.ko` модулей).
  * Отключены: `CONFIG_FW_LOADER_USER_HELPER` (убирает 60-секундные зависания udev), `CONFIG_MODULE_SIG`, `CONFIG_MODULE_SIG_FORCE`, `CONFIG_ANDROID_PARANOID_NETWORK`.

### 2.3. Патчи ядра (4 ключевых исправления)

#### 1) GPU PowerVR GE8320 — несовпадение ABI прошивки и драйвера (`rgx_fwif_km.h`)
При первом запуске GPU падал/не инициализировался, потому что бинарная прошивка `/vendor/firmware/rgx.fw` в прошивке Oppo ожидает поле `ui32ServerCommonContextID` в структуре `RGXFWIF_FWCOMMONCONTEXT` со сдвигом на **+4 байта** (смещение `+80` занимает зарезервированное 32-битное поле, отсутствующее в открытых исходниках ядра `m1.13ED5776728`).

* **Файл:** `kernel/drivers/gpu/mediatek/gpu_rgx/m1.13ED5776728/services/include/rogue/rgx_fwif_km.h`
  После строки `IMG_UINT32 ui32PrioritySeqNum;` добавлено:
  ```c
  IMG_UINT32				ui32ReservedBeforeServerCtxID; /*!< Matches stock rgx.fw/kernel ABI (+80) */
  ```
* **Файл:** `kernel/drivers/gpu/mediatek/gpu_rgx/m1.13ED5776728/include/config_kernel_user_mt6765.h`
  Включён `#define MTK_USE_HW_APM`.
* **Результат:** в `/sys/kernel/debug/pvr/status` — `Driver Status: OK`, `Firmware Status: OK`, `HWR Event Count: 0`, OpenCL-тест (`clFinish err=0`) и графический стек заработали стабильно.

#### 2) Тачскрин (`touchpanel_common_driver.c`) — отбраковка в `libinput`
В первых тестовых сборках дисплей показывал картинку, но свайпы и тач не работали. Диагностика показала, что драйвер тачскрина Oppo регистрирует `ABS_MT_TOUCH_MAJOR`, но не регистрирует `ABS_MT_WIDTH_MAJOR` и `ABS_MT_PRESSURE`, из-за чего `libinput` считал устройство некорректным (`kernel bug`).

* **Файл:** `kernel/drivers/input/touchscreen/oplus_touchscreen/touchpanel_common_driver.c`
  После `input_set_abs_params(ts->input_dev, ABS_MT_TOUCH_MAJOR, 0, 255, 0, 0);` добавлено:
  ```c
  input_set_abs_params(ts->input_dev, ABS_MT_WIDTH_MAJOR, 0, 255, 0, 0);
  input_set_abs_params(ts->input_dev, ABS_MT_PRESSURE, 0, 255, 0, 0);
  ```
* **Результат:** `libinput list-devices` корректно распознаёт `touchpanel` (`/dev/input/event2`) с возможностями `keyboard touch`.

#### 3) Кнопка питания и чёрный экран после пробуждения (`primary_display.c`)
После выключения экрана по таймауту или кнопке питания при попытке разбудить телефон картинка не появлялась:
1. Пока дисплей в `DISP_SLEPT`, `primary_display_setbacklight()` выводил `Sleep State set backlight invald` и отбрасывал установку яркости.
2. Локальный `static unsigned int last_level;` хранил старое значение, и при пробуждении в `primary_display_resume()` (`FB_RESUME`) подсветка оставалась равной `0`.

* **Файл:** `kernel/drivers/misc/mediatek/video/mt6765/videox/primary_display.c`
  Добавлено глобальное отслеживание состояния подсветки (`g_bl_last_level`, `g_bl_pending_level`, `g_bl_last_nonzero = 255`, `g_bl_pending_valid`):
  * при уходе в `DISP_SLEPT` сбрасывается `g_bl_last_level = 0`;
  * вызовы `primary_display_setbacklight(level)` во время `DISP_SLEPT` сохраняют `g_bl_pending_level` (и `g_bl_last_nonzero`);
  * в `primary_display_resume()` при `was_slept && primary_display_get_power_mode_nolock() == FB_RESUME` принудительно вызывается `primary_display_setbacklight(restore_bl)`.
* **Результат:** экран и подсветка (`lcd-backlight = 255`) стабильно включаются по кнопке питания.

#### 4) Полный объём ОЗУ 4 ГБ
В финальной упаковке `halium-boot-sdcard.img` удалён временный параметр `mem=3072M` из cmdline — система видит `MemTotal: 3887492 kB`.

### 2.4. Сборка `initrd` под microSD и правки `rootfs`
1. **Хук ожидания microSD в `initrd.img-halium-generic`:**
   В распакованный `initrd` добавлен скрипт `scripts/init-premount/wait_sdcard` (и прописан первой строкой в `scripts/init-premount/ORDER`), который ждёт появления `/dev/mmcblk1p1` до 10 секунд (20 × 0.5 с), а в `cmdline` передан `datapart=/dev/mmcblk1p1`.
2. **Монтирование Android-разделов (`/usr/sbin/mount-android.sh`):**
   * Добавлено монтирование `/dev/mapper/dynpart-odm*` в `/odm` (`ro`).
   * Исправлен поиск fstab: `ls /vendor/etc/fstab.* | grep -v enableswap | head -n 1`, чтобы скрипт не выбирал `fstab.enableswap` вместо `fstab.mt6765`.
3. **Загрузка модулей ядра и Wi-Fi (`MT6631`):**
   Если загрузить `wlan_drv_gen4m.ko` слишком рано (до инициализации `wmt_loader` внутри Android-контейнера), переменная ядра `gConEmiPhyBaseFinal` остаётся равной `0` вместо `0xbe000000`, и Wi-Fi не включается.
   * `/usr/bin/oppo-a17-modules.sh` (до `lxc@android.service`) копирует `.ko` из `/vendor/lib/modules` в `/lib/modules/$(uname -r)/vendor/`, запускает `depmod -a` и грузит базовые модули: `mt6357_accdet wmt_drv connfem bt_drv_connac1x gps_drv fmradio_drv_mt6631 wmt_chrdev_wifi fpsgo`.
   * `/usr/bin/droidian-boot-wlan.sh` (после старта контейнера) ждёт в цикле `lxc-attach -n android -- getprop vendor.connsys.driver.ready` == `yes`, затем загружает `wlan_drv_gen4m` и активирует Wi-Fi записью `1` в `/dev/wmtWifi`.
4. **Масштаб Phosh и терминал (`kgx`) / GTK4:**
   * Включён `scale-to-fit = true` и `auto-maximize = true` для `sm.puri.phoc` (`/usr/share/glib-2.0/schemas/20_oppo-a17-display.gschema.override`), а в `/etc/phosh/phoc.ini` для `HWCOMPOSER-*` выставлен `scale = 1.75`, чтобы диалоги (например, выбор часового пояса при первом запуске) помещались в экран.
   * Для терминала `kgx` создана обёртка `/usr/local/bin/kgx` с `GSK_RENDERER=cairo` (обновлен `/usr/share/dbus-1/services/org.gnome.Console.service`).
   * В `/etc/profile.d/zz-gnome-vars.sh` и `/etc/environment.d/90-oppo-a17-gsk.conf` задан `GSK_RENDERER=cairo` (вместо `gl`) для обхода артефактов GTK4 на PowerVR GE8320.

---

## 3. Инструкция по установке готовых образов (microSD, слот `_b`)

### Что понадобится
* Телефон Oppo A17 с разблокированным загрузчиком (`fastboot` открыт), активный слот `_b`, отключённый AVB (`vbmeta_b` с флагами `0x3`, при необходимости прошить с `--disable-verity --disable-verification`).
* MicroSD-карта (достаточно от 16 ГБ и выше; все данные на ней будут стёрты!).
* Готовые файлы из папки проекта:
  * `out\halium-boot-sdcard.img` (образ ядра + `initrd` под microSD, `sha256: dc033af949c89515efc3d5f940aaf75ccf5608a72601e117d5077e5617532037`)
  * `out\rootfs_oppo_a17.img.zst` (образ системы Droidian API 32, ~1.43 ГБ в сжатом виде, 6 ГБ распакованный `ext4`)
  * `backups\boot_b.img` (родной `boot_b` для отката)

### Шаг 1. Подготовка microSD-карты (из Android через `adb` с root)
1. Вставить microSD в телефон, открыть `adb shell`:
   ```sh
   su -c '
     umount /mnt/media_rw/* /storage/* 2>/dev/null || true
     mkfs.ext4 -F -L droidian /dev/block/mmcblk1p1
     mkdir -p /data/local/tmp/sd
     mount -t ext4 /dev/block/mmcblk1p1 /data/local/tmp/sd
   '
   ```
2. Закинуть и распаковать `rootfs_oppo_a17.img.zst` в `rootfs.img` в корень microSD:
   ```cmd
   adb push out\rootfs_oppo_a17.img.zst /data/local/tmp/sd/rootfs.img.zst
   adb shell "su -c 'zstd -d /data/local/tmp/sd/rootfs.img.zst -o /data/local/tmp/sd/rootfs.img && rm -f /data/local/tmp/sd/rootfs.img.zst && sync && umount /data/local/tmp/sd'"
   ```

### Шаг 2. Прошивка ядра через `fastboot`
```cmd
adb reboot bootloader
fastboot flash boot_b out\halium-boot-sdcard.img
fastboot reboot
```

### Шаг 3. Первое подключение и вход
* После загрузки телефон поднимет сетевой интерфейс **USB RNDIS** (`10.15.19.x` со стороны Droidian; при ошибке на этапе initramfs доступен `telnet 192.168.2.15`).
* Подключение по SSH (и по USB `10.15.19.82`, и позже по Wi-Fi):
  * **Пользователь:** `droidian`
  * **Пароль:** `1234`
  ```cmd
  ssh droidian@10.15.19.82
  ```

### Откат обратно в Android
В любой момент переведите телефон в `fastboot` (кнопками или `adb`/`ssh` командой перезагрузки в bootloader) и верните стоковый/Magisk `boot_b`:
```cmd
fastboot flash boot_b backups\boot_b.img
fastboot reboot
```

---

## 4. Расширение памяти (образ `rootfs.img` + внутренние 47.5 ГБ eMMC `userdata`)

Изначально образ `rootfs.img` занимает ~6 ГБ, поэтому место быстро заканчивается при установке пакетов. Решено двумя шагами прямо из работающего Droidian (по SSH с `sudo`):

### 4.1. Увеличение корневой ФС (`rootfs.img` на microSD) до 12.5 ГБ
*(если на карте памяти хватает свободного места; нужен пакет `e2fsprogs`)*:
```sh
sudo truncate -s 12800M /userdata/rootfs.img
sudo losetup -c /dev/loop0
sudo resize2fs /dev/loop0
df -h /
```
*(В итоге `/` расширяется с 6 ГБ до ~13 ГБ без потери данных.)*

### 4.2. Подключение внутренних 47.5 ГБ (`userdata` -> `/dev/mmcblk0p53`)
> **Внимание!** Раздел `userdata` на телефоне от Android зашифрован (`inlinecrypt`). Форматирование **безвозвратно сотрёт** прежние Android-данные пользователя.

1. Отформатировать `/dev/mmcblk0p53` в `ext4`:
   ```sh
   sudo mkfs.ext4 -F -L internal_data /dev/mmcblk0p53
   UUID=$(sudo blkid -s UUID -o value /dev/mmcblk0p53)
   echo "$UUID"
   ```
2. Добавить автоподключение в `/etc/fstab` (с `nofail`, чтобы система грузилась в любом случае):
   ```sh
   sudo mkdir -p /mnt/internal
   sudo cp -a /etc/fstab /etc/fstab.orig
   echo "UUID=$UUID /mnt/internal ext4 defaults,noatime,nofail 0 2" | sudo tee -a /etc/fstab
   sudo mount /mnt/internal
   sudo chown droidian:droidian /mnt/internal
   ln -sfn /mnt/internal /home/droidian/Internal
   ```
После этого в `df -h` появляется ~47 ГБ свободного места в `/mnt/internal` и симлинк `~/Internal`.

---

## 5. Настройка рабочего стола по RDP с Windows (`xrdp` + `xorgxrdp` + XFCE4)

В Droidian по умолчанию используется Wayland-композитор `phoc`. Связка `wayvnc` + `xrdp (libvnc.so)` на этой версии Debian не подходит (у `wayvnc 0.9.1` нет совместимой обычной VNC-парольной авторизации с `libvnc.so`, плюс виртуальный экран блокируется при выключении дисплея телефона). Оптимальное решение — независимая X11-сессия XFCE4 через `xrdp` + `xorgxrdp` (телефонный экран при этом живёт своей жизнью).

### 5.1. Установка пакетов
```sh
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  xrdp xorgxrdp xauth xfce4-session xfwm4 xfce4-panel xfdesktop4 xfce4-terminal dbus-x11 thunar
sudo adduser xrdp ssl-cert
```
*(Пакет `xauth` обязателен — без него `xrdp-sesman` пишет `sh: 1: xauth: not found`.)*
В `/etc/X11/Xwrapper.config` проверить `allowed_users=anybody`.

### 5.2. Исправление падения `Xorg` (`Segmentation fault at address 0xc2d8`)
По умолчанию `xorgxrdp` пытается открыть `/dev/dri/renderD128` (`pvr`) и инициализировать `GLX`/`AIGLX`, из-за чего `Xorg` на PowerVR падает с `Segmentation fault`. При этом модуль `glamoregl` удалять нельзя — без него `libxorgxrdp.so` не загружается (`undefined symbol: glamor_xv_init`).

В `/etc/X11/xrdp/xorg.conf` (оригинал предварительно сохранить в `xorg.conf.orig`):
1. В `Section "ServerFlags"` добавить `Option "AIGLX" "off"`.
2. В `Section "Module"` закомментировать `# Load "glx"` (но оставить `Load "glamoregl"`!).
3. В `Section "Device"` заменить `DRMDevice` и `DRI3`:
   ```apache
   Option "DRMDevice" ""
   Option "DRI3" "0"
   ```
4. В конец файла добавить:
   ```apache
   Section "Extensions"
       Option "GLX" "Disable"
   EndSection
   ```

### 5.3. Исправление раскладки в окне логина `xrdp` (нельзя переключиться на английский)
Если при подключении из Windows (`mstsc`) была активна русская раскладка, `xrdp` загружает карту клавиш `/etc/xrdp/km-00000419.ini`, в которой нет латиницы, а переключить язык в окне входа `xrdp` нельзя.
В `/etc/xrdp/xrdp.ini` (с сохранением `xrdp.ini.orig`) раскомментировать:
```ini
xrdp.override_keylayout=0x00000409
```
Теперь экран логина `xrdp` всегда принимает латиницу (`droidian` / `1234`), независимо от текущей раскладки Windows.

### 5.4. Исправление чёрного экрана с курсором и изоляция XFCE от Phosh
Две причины, из-за которых после входа в RDP был чёрный экран с одним курсором:
1. Если `GDK_BACKEND` не задан явно как `x11` и используется общий `XDG_RUNTIME_DIR=/run/user/32011` (где лежит `wayland-0` от Phosh), то `xfce4-session`, `xfce4-panel` и `xfdesktop` отрисовываются на физический Wayland-экран телефона (`phoc`, `layer shell`), а Xorg `:10` остаётся пустым.
2. `xfce4-session` при запуске синхронно вызывает `gpgconf --kill gpg-agent`, который намертво зависает на сокете Phosh.

**Решение 1 — `/home/droidian/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml`:**
Отключить запуск `ssh-agent` и `gpg-agent` в `xfce4-session`:
```xml
  <property name="startup" type="empty">
    <property name="ssh-agent" type="empty">
      <property name="enabled" type="bool" value="false"/>
    </property>
    <property name="gpg-agent" type="empty">
      <property name="enabled" type="bool" value="false"/>
    </property>
  </property>
```

**Решение 2 — `/etc/xrdp/startwm.sh`** (с изолированным `XDG_RUNTIME_DIR`, сбросом Wayland/GLES-переменных Phosh и отдельной шиной D-Bus):
```sh
#!/bin/sh
if test -r /etc/profile; then
	. /etc/profile
fi
if test -r ~/.profile; then
	. ~/.profile
fi

unset WAYLAND_DISPLAY WAYLAND_SOCKET EGL_PLATFORM GSK_RENDERER GDK_GL GST_GL_API
unset COGL_DISABLE_MAPBUFFERRANGE LD_PRELOAD MOZ_ENABLE_WAYLAND QT_IM_MODULE QT_WAYLAND_DISABLE_WINDOWDECORATION
unset DBUS_SESSION_BUS_ADDRESS

export GDK_BACKEND=x11
export QT_QPA_PLATFORM=xcb
export CLUTTER_BACKEND=x11
export SDL_VIDEODRIVER=x11
export XDG_SESSION_TYPE=x11
export XDG_CURRENT_DESKTOP=XFCE
export XDG_SESSION_DESKTOP=xfce
export DESKTOP_SESSION=xfce
export XDG_MENU_PREFIX=xfce-
export XDG_CONFIG_DIRS="/etc/xdg/xrdp-autostart:/etc/xdg"
export XDG_DATA_DIRS="/usr/share/xfce4:/usr/local/share/:/usr/share/"

XRDP_RT="/tmp/xrdp-runtime-$(id -u)"
mkdir -p -m 0700 "$XRDP_RT"
export XDG_RUNTIME_DIR="$XRDP_RT"

exec > /home/droidian/.xsession-errors 2>&1
exec dbus-run-session -- startxfce4
```
Перезапуск служб: `sudo systemctl restart xrdp xrdp-sesman`. Подключение из Windows: `mstsc` -> IP телефона (порт `3389`), логин `droidian`, пароль `1234`.

---

## 6. Оптимизация производительности (убираем лаги в RDP и системе)

Главная причина жёстких лагов — демон `mobile-power-saver` (`org.adishatz.Mps`), который при погашенном экране телефона переводил оба кластера CPU в `powersave` (**900 МГц** и **400 МГц** вместо **2.3 ГГц** и **1.8 ГГц**) и включал заморозку фоновых сервисов (`suspend-services = true`), а также тяжёлое 32-битное кодирование `EGFX / RemoteFX Pro` по Wi-Fi 2.4 ГГц.

### Что было сделано:
1. **Отключение агрессивного троттлинга CPU при погашенном экране:**
   * В `org.adishatz.Mps` отключены `screen-off-power-saving` и `suspend-services`, закреплён override `/usr/share/glib-2.0/schemas/30_oppo-a17-performance.gschema.override` + `glib-compile-schemas /usr/share/glib-2.0/schemas`.
   * Профиль питания `UPower.PowerProfiles` переведён в `balanced`.
   * Для `policy0` и `policy4` выставлен governor `schedutil` (закреплён при загрузке в `/etc/tmpfiles.d/oppo-a17-cpufreq.conf`), на `wlan0` отключён `power_save`.
2. **Тюнинг ZRAM (`lz4`) и сетевых буферов (`/etc/sysctl.d/99-oppo-a17-perf.conf`):**
   ```ini
   vm.swappiness=60
   vm.page-cluster=0
   vm.vfs_cache_pressure=100
   net.core.rmem_max=4194304
   net.core.wmem_max=4194304
   ```
   (`vm.page-cluster=0` критичен для ZRAM — ядро читает по 1 странице вместо 8, не тратя CPU на лишнюю распаковку соседних страниц; в системе Droidian после перезагрузки `vm.swappiness` также может переопределяться zram-сервисом в `160`, что нормально для ZRAM).
3. **Оптимизация `xrdp` (`/etc/xrdp/xrdp.ini`):**
   * Выставлены `max_bpp=16` и `allow_multimon=false` (вдвое меньше трафика и нагрузка на CPU по сравнению с `32` bpp / `RFX Pro`, при сохранении `bitmap_cache=true`, `bitmap_compression=true`, `bulk_compression=true`, `use_fastpath=both`, `tcp_nodelay=true`).
4. **Облегчение XFCE-сессии только для RDP (без влияния на Phosh):**
   * В `/etc/xdg/xrdp-autostart/autostart/` созданы заглушки с `Hidden=true` для `org.gnome.Calls-daemon.desktop`, `sm.puri.Chatty-daemon.desktop`, `org.gnome.clocks-daemon.desktop`, `org.gnome.Evolution-alarm-notify.desktop`, `org.gnome.Software.desktop`, `geoclue-demo-agent.desktop`, `at-spi-dbus-bus.desktop` и лишних `org.gnome.SettingsDaemon.*.desktop` (подключаются только в `startwm.sh` через `XDG_CONFIG_DIRS`).
   * В `/home/droidian/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml`: `use_compositing=false`, `box_move=true`, `box_resize=true` (перемещение окон контуром без перерисовки содержимого по сети).
   * В `xsettings.xml`: `Gtk/EnableAnimations=false`, `Net/EnableEventSounds=false`, `Net/EnableInputFeedbackSounds=false`.
5. **Совет в клиенте `mstsc` на Windows:**
   В окне подключения **Показать параметры → Взаимодействие** выбрать скорость **Модем / Низкоскоростная широкополосная связь** (или отключить сглаживание шрифтов / отображение содержимого окна при перетаскивании) для минимальной задержки.
