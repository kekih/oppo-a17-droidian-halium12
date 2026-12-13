#!/bin/sh
# Place at scripts/init-premount/wait_sdcard inside initrd.img-halium-generic
# and register first in scripts/init-premount/ORDER:
# /scripts/init-premount/wait_sdcard "$@"
# [ -e /conf/param.conf ] && . /conf/param.conf

PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0;; esac

echo "Waiting for microSD (/dev/mmcblk1)..." > /dev/kmsg
i=0
while [ ! -b /dev/mmcblk1p1 ] && [ ! -b /dev/mmcblk1p2 ] && [ $i -lt 20 ]; do
  sleep 0.5
  i=$((i+1))
done
[ -b /dev/mmcblk1p1 ] && echo "Found /dev/mmcblk1p1" > /dev/kmsg || true
[ -b /dev/mmcblk1p2 ] && echo "Found /dev/mmcblk1p2" > /dev/kmsg || true
exit 0
