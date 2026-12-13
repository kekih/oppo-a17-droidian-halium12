# Oppo A17 (CPH2477) — Сводка информации об устройстве

Собранная через ADB (с root-правами Magisk) информация для подготовки порта нативного Linux (Droidian / Halium 12 или postmarketOS).

---

## 1. Идентификация и текущая система

| Параметр | Значение |
|---|---|
| **Устройство (Device ID)** | `CPH2477` (`ossi`, `k65v1_64_bsp`, `prjname=22263`) |
| **Serial (ADB)** | `<REDACTED>` |
| **SoC / Платформа** | `MT6765G` (`ro.board.platform=mt6765`, `ro.hardware=mt6765`) |
| **CPU** | 8× ARM Cortex-A53 (`aarch64`, `CPU part: 0xd03`, rev 4) |
| **RAM (`MemTotal`)** | `3 887 756 kB` (~3.71 GiB) |
| **Хранилище** | eMMC `mmcblk0` (`61 071 360` блоков × 1 KB ≈ 58.2 GiB) |
| **Текущая ОС (GSI)** | `lineage_arm64_bvN4-userdebug 17 CP2A.260605.016` |
| **Вендор (база)** | `oplus/ossi/ossi:12/SP1A.210812.016/1758881310522:user/release-keys` (ColorOS V12.1 / Android 12, VNDK/target-level 5, SDK 31) |
| **Активный слот** | `_b` (`androidboot.slot_suffix=_b`, A/B + Virtual A/B, Dynamic Partitions) |
| **Verified Boot / AVB** | `androidboot.verifiedbootstate=orange`, AVB 1.2 |
| **Шифрование `/data`** | FBE (`ro.crypto.type=file`, `aes-256-cts`) |

---

## 2. Ядро Linux и тулчейн сборки

* **`uname -a`:** `Linux localhost 4.19.191+ #1 SMP PREEMPT Fri Sep 26 18:12:54 CST 2025 aarch64`
* **Компилятор стокового ядра:** `Android (6443078 based on r383902) clang version 11.0.1` + `LLD 11.0.1`
* **Kernel cmdline:**
  * `console=tty0 console=ttyS0,921600n1`
  * `androidboot.hardware=mt6765`
  * `androidboot.boot_devices=bootdevice,soc/11230000.mmc,11230000.mmc,soc/11230000.msdc,11230000.msdc`
  * `androidboot.slot_suffix=_b` `androidboot.slot=b`
  * `androidboot.dtb_idx=0` `androidboot.dtbo_idx=6`
  * `lcm=1-oplus22261_ili9883c_hlt_hdp_dsi_vdo_lcm--1-fps=5996`
  * `lcdgateic=OCP2130`
  * `mtk_printk_ctrl.disable_uart=1`

---

## 3. Аппаратные компоненты (по sysfs, DTB и `lsmod`)

| Подсистема | Обнаруженные драйверы / устройства |
|---|---|
| **GPU / DRM** | `13000000.mfg_doma` (`/dev/dri/card0`, `/dev/dri/renderD128`), `CONFIG_MTK_GPU_VERSION="rgx doma m1.11ED5425693"`, `ro.hardware.egl=meow` |
| **Дисплей (LCM)** | `oplus22261_ili9883c_hlt_hdp_dsi_vdo_lcm` (`720x1612`, 32 bpp, `fb0 -> mtkfb@0`, bias `LCD_BIAS_SM5109` @ `3-003e` / gate `OCP2130`) |
| **HWC / Graphics HAL** | `ro.hardware.hwcomposer=mtk_common`, `android.hardware.graphics.composer@2.1`, `allocator@4.0`, `mapper@4.0` |
| **Тачскрин** | `gt1151` (`i2c 0-0014`), устройства ввода `touchpanel`, `touchpanel_kpd` |
| **Кнопки / Разъём** | `mtk-kpd`, `mtk-pmic-keys`, `mt63xx-accdet Headset` (модуль `mt6357_accdet`) |
| **PMIC / Зарядка / USB-C** | `mt6357` (`mtk-gauge`, `mt6357-charger-type-detection`), `subpmic_pmu` (`5-0034`), `bq25601` (`5-006b`), `usb_type_c_wusb3801` (`5-0060`) |
| **Wi-Fi / BT / GPS / FM** | Combo-чип MT6631 (`connac1x`): модули `/vendor/lib/modules/wmt_drv.ko`, `wlan_drv_gen4m.ko`, `wmt_chrdev_wifi.ko`, `bt_drv_connac1x.ko`, `gps_drv.ko`, `fmradio_drv_mt6631.ko`, `connfem.ko` |
| **Аудио** | `sia81xx-i2c` (`5-0058`), `aw87xxx_pa_2_x_0` (`5-005b`), `android.hardware.audio@7.0` |
| **Камеры** | I2C: `camera_main` (`2-001a`), `camera_main_two` (`2-002d`), `camera_main_af` (`2-0018`), `camera_main_eeprom` (`2-0050`), `camera_sub` (`4-002d`), `camera_sub_eeprom` (`4-0052`), `strobe_main` (`5-0063`); HAL `camera.provider@2.6` |
| **Сканер отпечатка / NFC** | В DT присутствуют узлы `silead_fp`, `oplus_fp_common`, `nfc` / `pn544` (`3-0008`, `3-0028`) |

---

## 4. Схема разделов (A/B + Dynamic Partitions)

Ключевые физические разделы:

* **Загрузка текущего слота `_b`:**
  * `boot_b` -> `/dev/block/mmcblk0p44` (`65 536` KB = 64 MB)
  * `vendor_boot_b` -> `/dev/block/mmcblk0p45` (`65 536` KB = 64 MB)
  * `dtbo_b` -> `/dev/block/mmcblk0p46` (`8 192` KB = 8 MB)
  * `vbmeta_b` -> `/dev/block/mmcblk0p50` (`8 192` KB)
  * `vbmeta_system_b` -> `/dev/block/mmcblk0p51` (`8 192` KB)
  * `vbmeta_vendor_b` -> `/dev/block/mmcblk0p52` (`8 192` KB)
  * `lk_b` -> `/dev/block/mmcblk0p43` (`5 120` KB)
  * `preloader_b` -> `/dev/block/mmcblk0boot1`
* **Слот `_a`:** `boot_a` (`mmcblk0p30`), `vendor_boot_a` (`mmcblk0p31`), `dtbo_a` (`mmcblk0p32`), `vbmeta_a` (`mmcblk0p34`) и т.д.
* **Основные разделы:**
  * `super` -> `/dev/block/mmcblk0p49` (`9 961 472` KB ≈ 9.5 GiB; содержит динамические `system_b`, `vendor_b`, `odm_b`, `product_b`, `system_ext_b`, `my_*_b` в форматах `ext4`/`erofs`)
  * `userdata` -> `/dev/block/mmcblk0p53` (`49 779 680` KB ≈ 47.5 GiB)
  * `nvram` (`mmcblk0p19`), `nvdata` (`mmcblk0p10`), `nvcfg` (`mmcblk0p9`), `proinfo` (`mmcblk0p18`), `seccfg` (`mmcblk0p15`) — критичны для IMEI и состояния загрузчика.

---

## 5. Аудит текущего конфига ядра (`kernel_config.txt`) для Linux / Halium 12

### Уже включено (`=y`)
* `CONFIG_IKCONFIG=y`, `CONFIG_IKCONFIG_PROC=y` (`/proc/config.gz` доступен)
* `CONFIG_CGROUPS=y`, `CONFIG_MEMCG=y`, `CONFIG_CGROUP_FREEZER=y`
* `CONFIG_NAMESPACES=y`, `CONFIG_UTS_NS=y`, `CONFIG_PID_NS=y`, `CONFIG_NET_NS=y`
* `CONFIG_EPOLL=y`, `CONFIG_SIGNALFD=y`, `CONFIG_TIMERFD=y`, `CONFIG_AIO=y`, `CONFIG_SECCOMP=y`, `CONFIG_INOTIFY_USER=y`
* `CONFIG_ASHMEM=y`, `CONFIG_ANDROID_BINDER_IPC=y`, `CONFIG_ANDROID_BINDERFS=y`
* `CONFIG_DRM=y`, `CONFIG_DRM_KMS_HELPER=y`, `CONFIG_FB=y`
* `CONFIG_USB_CONFIGFS=y`, `CONFIG_USB_F_RNDIS=y`, `CONFIG_USB_CONFIGFS_RNDIS=y`
* `CONFIG_EXT4_FS=y`, `CONFIG_F2FS_FS=y`, `CONFIG_EROFS_FS=y`, `CONFIG_OVERLAY_FS=y`, `CONFIG_TMPFS_POSIX_ACL=y`, `CONFIG_TMPFS_XATTR=y`
* `CONFIG_TUN=y`, `CONFIG_VETH=y`, `CONFIG_BRIDGE=y`, `CONFIG_MODULES=y`

### Отключено (`is not set`), но потребуется включить при сборке ядра под Halium / Droidian
* `CONFIG_DEVTMPFS` (и `CONFIG_DEVTMPFS_MOUNT`) — обязательно для udev / Linux userspace
* `CONFIG_VT`, `CONFIG_VT_CONSOLE`, `CONFIG_FRAMEBUFFER_CONSOLE` — желательно для консоли/TTY
* `CONFIG_SYSVIPC`, `CONFIG_POSIX_MQUEUE` — нужны многим Linux-демонам и systemd
* `CONFIG_FHANDLE` — обязательно для `systemd`
* `CONFIG_CGROUP_DEVICE`, `CONFIG_CGROUP_PIDS`, `CONFIG_USER_NS` — нужны для LXC / systemd / контейнеров
* `CONFIG_SECURITY_APPARMOR` — нужен для профилей AppArmor в Halium/Droidian/Ubuntu Touch (сейчас используется только SELinux)
* `CONFIG_NF_TABLES` — нужен для современного `nftables` / фаервола в Debian/Droidian
* `CONFIG_BINFMT_MISC`, `CONFIG_AUTOFS_FS` / `CONFIG_AUTOFS4_FS`, `CONFIG_SQUASHFS` (по необходимости)

---

