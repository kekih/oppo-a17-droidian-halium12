# Oppo A17 (CPH2477 / MT6765G) — Native Linux Port (Droidian / Halium 12)

Порт нативного Linux (**Droidian API 32 / Halium 12**, ядро `4.19.191+`) для смартфона **Oppo A17 (`CPH2477`, `MT6765G`, PowerVR `GE8320`)** с установкой на microSD.

## Скачать готовые файлы

Готовые образы (`halium-boot-sdcard.img`, `rootfs_oppo_a17.img.zst`, `modules-4.19.191+.tar.gz`) загружены в раздел [**Releases**](https://github.com/kekih/oppo-a17-droidian-halium12/releases/latest):

* `halium-boot-sdcard.img` — образ загрузки (`boot_b`) с пропатченным ядром и `initrd` под microSD (`/dev/mmcblk1p1`)
* `rootfs_oppo_a17.img.zst` — сжатый базовый образ Droidian API 32 (6 GiB `ext4`)
* `modules-4.19.191+.tar.gz` — скомпилированные модули ядра (дополнительно, уже вшиты в `rootfs_oppo_a17.img.zst`)

## Статус порта

* **Работает:**
  * Ядро Linux `4.19.191+` + LXC `android` (`/vendor` и `/odm` из `super`)
  * Полные **4 ГБ RAM** (`mem=3072M` убран)
  * GPU **PowerVR GE8320** (`Driver Status: OK`, `Firmware Status: OK`, `HWR Event Count: 0`, GLES/OpenCL)
  * Экран (`720×1612`) и пробуждение/подсветка по кнопке питания
  * Тачскрин (`gt1151` / `touchpanel` в `libinput`)
  * Wi-Fi (`MT6631` / `wlan0`), USB RNDIS (`10.15.19.82`), SSH (`droidian` / `1234`)
  * Масштабирование Phosh (`scale = 1.75` + `scale-to-fit`) и GTK4 (`GSK_RENDERER=cairo` для `kgx`/Настроек)
  * Удалённый рабочий стол по Windows **RDP** (`xrdp` + `xorgxrdp` + `XFCE4`) через `oppo-a17-postinstall.sh --with-rdp`
* **Не настраивалось:** мобильная связь и звонки (`ofono`).

## Документация и структура репозитория

* [INSTALL_DROIDIAN_SDCARD.md](INSTALL_DROIDIAN_SDCARD.md) — пошаговая инструкция по установке и откату
* [4PDA_ARTICLE.md](4PDA_ARTICLE.md) — полная статья для 4PDA (разбор всех патчей ядра, Wi-Fi, RDP, расширения памяти на 47.5 ГБ и оптимизации)
* [DEVICE_INFO.md](DEVICE_INFO.md) — аппаратная сводка Oppo A17 (`CPH2477`)
* [halium12_oppo_a17.config](halium12_oppo_a17.config) — фрагмент конфигурации ядра для Halium 12
* [patches/](patches/) — точные патчи ядра (`rgx_fwif_km.h`, `touchpanel_common_driver.c`, `primary_display.c`), хук `wait_sdcard` и правка `mount-android.sh`
* [scripts/oppo-a17-postinstall.sh](scripts/oppo-a17-postinstall.sh) — скрипт пост-установочной настройки внутри Droidian (Wi-Fi порядок загрузки, масштаб экрана, `GSK_RENDERER=cairo`, отключение троттлинга `mobile-power-saver`, ZRAM и опциональная установка RDP)
* [SHA256SUMS.txt](SHA256SUMS.txt) — контрольные суммы релизных файлов

## Исходники ядра
База: [`oppo-source/android_kernel_oppo_mt6765`](https://github.com/oppo-source/android_kernel_oppo_mt6765) (ветка `oppo/mt6765_s_12.1.1_a17`), тулчейн AOSP Clang `11.0.1` (`r383902`).
