# Установка Droidian (Halium 12) на Oppo A17 (CPH2477) через microSD

> **Внимание:** Все действия выполняются на ваш страх и риск. Обязательно сделайте резервные копии критических разделов (`boot_b`, `dtbo_b`, `vbmeta_b`, `lk_b`, `preloader_b`, `nvram`, `nvdata`, `nvcfg`, `proinfo`, `persist`, `seccfg`) перед прошивкой!

## 1. Скачивание файлов

Скачайте со страницы [**Releases**](https://github.com/kekih/oppo-a17-droidian-halium12/releases/latest):
* `halium-boot-sdcard.img` — ядро `4.19.191+` (Halium 12) + `dtb` + `initrd` (с хуком `wait_sdcard` и `datapart=/dev/mmcblk1p1`)
* `rootfs_oppo_a17.img.zst` — базовый `zstd`-образ Droidian API 32 (6 GiB `ext4`), в который уже вшиты:
  * `devtools-api32` (SSH по USB RNDIS, журналы `systemd`)
  * модули ядра `/lib/modules/4.19.191+/`
  * патч `/usr/sbin/mount-android.sh` (`fstab.mt6765` + монтирование `/vendor` и `/odm` из `super`)
  * udev-правила MediaTek (`/etc/udev/rules.d/70-oppo-a17.rules`, `99-uinput.rules`)
  * базовые сервисы `oppo-a17-modules.service` и `ssh-fix.service`

Проверьте контрольные суммы по [SHA256SUMS.txt](SHA256SUMS.txt).

## 2. Подготовка microSD-карты (из Android через `adb shell` + `su`)

> На microSD (`mmcblk1p1`) все существующие данные будут удалены при форматировании.

1. Размонтировать карту памяти, отформатировать в `ext4` и смонтировать:
   ```sh
   adb shell "su -c 'umount /mnt/media_rw/* /storage/* 2>/dev/null || true; mkfs.ext4 -F -L droidian /dev/block/mmcblk1p1; mkdir -p /data/local/tmp/sd; mount -t ext4 /dev/block/mmcblk1p1 /data/local/tmp/sd'"
   ```
2. Отправить и распаковать `rootfs_oppo_a17.img.zst` как `rootfs.img`:
   ```sh
   adb push rootfs_oppo_a17.img.zst /data/local/tmp/sd/rootfs.img.zst
   adb shell "su -c 'zstd -d /data/local/tmp/sd/rootfs.img.zst -o /data/local/tmp/sd/rootfs.img && rm -f /data/local/tmp/sd/rootfs.img.zst && sync && umount /data/local/tmp/sd'"
   ```

## 3. Прошивка ядра через `fastboot` (активный слот `_b`, отключённый AVB на `vbmeta_b`)

```sh
adb reboot bootloader
fastboot flash boot_b halium-boot-sdcard.img
fastboot reboot
```

## 4. Первое подключение и пост-установочная настройка

* **SSH по USB RNDIS:** `ssh droidian@10.15.19.82` (пароль по умолчанию: `1234`)
* **Telnet в initrd (при ошибках ранней загрузки):** `telnet 192.168.2.15`
* После первого входа по SSH можно применить твики Wi-Fi (`droidian-boot-wlan.sh`), масштаба Phosh (`1.75` + `scale-to-fit`), `GSK_RENDERER=cairo`, оптимизации питания и (опционально) установку RDP (`xrdp` + `XFCE4`) скриптом [scripts/oppo-a17-postinstall.sh](scripts/oppo-a17-postinstall.sh):
  ```sh
  sudo bash oppo-a17-postinstall.sh          # Wi-Fi + экран + GTK4 cairo + производительность
  sudo bash oppo-a17-postinstall.sh --with-rdp  # то же + установка xrdp и XFCE4
  ```

## Откат обратно в Android

В любой момент из `fastboot`:
```sh
fastboot flash boot_b <ваш_бэкап_boot_b.img>
fastboot reboot
```
