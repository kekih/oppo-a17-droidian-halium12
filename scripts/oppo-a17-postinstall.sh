#!/bin/bash
set -e

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash $0 [--with-rdp]"
  exit 1
fi

WITH_RDP=0
if [ "${1:-}" = "--with-rdp" ]; then
  WITH_RDP=1
fi

echo "=== 1. Fix Wi-Fi module load order (wait for vendor.connsys.driver.ready=yes) ==="
cat << 'EOF' > /usr/bin/oppo-a17-modules.sh
#!/bin/bash
KVER=$(uname -r)
mkdir -p "/lib/modules/${KVER}/vendor"
if [ -d /vendor/lib/modules ]; then
  cp -af /vendor/lib/modules/*.ko "/lib/modules/${KVER}/vendor/" 2>/dev/null || true
fi
depmod -a "${KVER}" || true

for name in mt6357_accdet wmt_drv connfem bt_drv_connac1x gps_drv fmradio_drv_mt6631 wmt_chrdev_wifi fpsgo; do
  modprobe -f "$name" 2>/dev/null || insmod "/vendor/lib/modules/${name}.ko" 2>/dev/null || true
done
exit 0
EOF
chmod +x /usr/bin/oppo-a17-modules.sh

cat << 'EOF' > /usr/bin/droidian-boot-wlan.sh
#!/bin/sh
[ -e /sys/kernel/boot_wlan/boot_wlan ] && echo 1 > /sys/kernel/boot_wlan/boot_wlan
[ -e /dev/wlan ] && echo ON > /dev/wlan

for i in $(seq 1 30); do
  READY=$(lxc-attach -n android -- getprop vendor.connsys.driver.ready 2>/dev/null)
  if [ "$READY" = "yes" ]; then
    break
  fi
  sleep 2
done

if ! lsmod | grep -q '^wlan_drv_gen4m'; then
  modprobe -f wlan_drv_gen4m 2>/dev/null || insmod /vendor/lib/modules/wlan_drv_gen4m.ko 2>/dev/null || true
fi

if [ -e /dev/wmtWifi ]; then
  for i in $(seq 1 15); do
    if echo 1 > /dev/wmtWifi 2>/dev/null; then
      break
    fi
    sleep 2
  done
fi
exit 0
EOF
chmod +x /usr/bin/droidian-boot-wlan.sh

echo "=== 2. Phosh scaling (scale-to-fit + 1.75) & GTK4 cairo renderer ==="
cat << 'EOF' > /usr/share/glib-2.0/schemas/20_oppo-a17-display.gschema.override
[sm.puri.phoc]
scale-to-fit=true
auto-maximize=true
EOF

if [ -f /etc/phosh/phoc.ini ]; then
  [ -f /etc/phosh/phoc.ini.orig ] || cp -a /etc/phosh/phoc.ini /etc/phosh/phoc.ini.orig
  python3 - << 'PY'
import re
p = "/etc/phosh/phoc.ini"
s = open(p).read()
s = re.sub(r'(\[output:HWCOMPOSER-[^\]]+\]\s*scale\s*=\s*)2(\.0+)?', r'\g<1>1.75', s)
open(p, "w").write(s)
PY
fi

if [ -f /etc/profile.d/zz-gnome-vars.sh ]; then
  [ -f /etc/profile.d/zz-gnome-vars.sh.orig ] || cp -a /etc/profile.d/zz-gnome-vars.sh /etc/profile.d/zz-gnome-vars.sh.orig
  sed -i 's/^export GSK_RENDERER=.*/export GSK_RENDERER=cairo/' /etc/profile.d/zz-gnome-vars.sh
fi
mkdir -p /etc/environment.d
cat << 'EOF' > /etc/environment.d/90-oppo-a17-gsk.conf
GSK_RENDERER=cairo
EOF

cat << 'EOF' > /usr/local/bin/kgx
#!/bin/sh
export GSK_RENDERER=cairo
exec /usr/bin/kgx "$@"
EOF
chmod +x /usr/local/bin/kgx
if [ -f /usr/share/dbus-1/services/org.gnome.Console.service ]; then
  [ -f /usr/share/dbus-1/services/org.gnome.Console.service.orig ] || cp -a /usr/share/dbus-1/services/org.gnome.Console.service /usr/share/dbus-1/services/org.gnome.Console.service.orig
  sed -i 's|^Exec=/usr/bin/kgx|Exec=/usr/local/bin/kgx|' /usr/share/dbus-1/services/org.gnome.Console.service
fi

echo "=== 3. Disable screen-off CPU powersave throttling & tune ZRAM ==="
cat << 'EOF' > /usr/share/glib-2.0/schemas/30_oppo-a17-performance.gschema.override
[org.adishatz.Mps]
screen-off-power-saving=false
suspend-services=false
EOF
glib-compile-schemas /usr/share/glib-2.0/schemas/

cat << 'EOF' > /etc/tmpfiles.d/oppo-a17-cpufreq.conf
w /sys/devices/system/cpu/cpufreq/policy0/scaling_governor - - - - schedutil
w /sys/devices/system/cpu/cpufreq/policy4/scaling_governor - - - - schedutil
EOF
for p in /sys/devices/system/cpu/cpufreq/policy*; do
  [ -w "$p/scaling_governor" ] && echo schedutil > "$p/scaling_governor" || true
done

cat << 'EOF' > /etc/sysctl.d/99-oppo-a17-perf.conf
vm.swappiness=60
vm.page-cluster=0
vm.vfs_cache_pressure=100
net.core.rmem_max=4194304
net.core.wmem_max=4194304
EOF
sysctl -p /etc/sysctl.d/99-oppo-a17-perf.conf || true

if [ "$WITH_RDP" -eq 1 ]; then
  echo "=== 4. Install and configure xrdp + xorgxrdp + XFCE4 ==="
  apt-get update
  DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends     xrdp xorgxrdp xauth xfce4-session xfwm4 xfce4-panel xfdesktop4 xfce4-terminal dbus-x11 thunar
  adduser xrdp ssl-cert || true

  if [ -f /etc/X11/Xwrapper.config ]; then
    sed -i 's/^allowed_users=.*/allowed_users=anybody/' /etc/X11/Xwrapper.config
  fi

  [ -f /etc/X11/xrdp/xorg.conf.orig ] || cp -a /etc/X11/xrdp/xorg.conf /etc/X11/xrdp/xorg.conf.orig
  python3 - << 'PY'
p = "/etc/X11/xrdp/xorg.conf"
s = open(p).read()
if 'Option "AIGLX" "off"' not in s:
    s = s.replace('Option "AutoAddGPU" "off"', 'Option "AutoAddGPU" "off"
    Option "AIGLX" "off"')
s = s.replace('    Load "glx"', '    # Load "glx"')
s = s.replace('Option "DRMDevice" "/dev/dri/renderD128"', 'Option "DRMDevice" ""')
s = s.replace('Option "DRI3" "1"', 'Option "DRI3" "0"')
if 'Option "GLX" "Disable"' not in s:
    s += '
Section "Extensions"
    Option "GLX" "Disable"
EndSection
'
open(p, "w").write(s)
PY

  [ -f /etc/xrdp/xrdp.ini.orig ] || cp -a /etc/xrdp/xrdp.ini /etc/xrdp/xrdp.ini.orig
  sed -i 's/^#xrdp.override_keylayout=0x00000409/xrdp.override_keylayout=0x00000409/' /etc/xrdp/xrdp.ini
  sed -i 's/^max_bpp=32/max_bpp=16/' /etc/xrdp/xrdp.ini
  sed -i 's/^allow_multimon=true/allow_multimon=false/' /etc/xrdp/xrdp.ini

  mkdir -p /etc/xdg/xrdp-autostart/autostart
  for d in     at-spi-dbus-bus.desktop geoclue-demo-agent.desktop     gnome-initial-setup-copy-worker.desktop gnome-initial-setup-first-login.desktop     mobi.phosh.PhoshTour-first-login.desktop org.gnome.Calls-daemon.desktop     org.gnome.clocks-daemon.desktop org.gnome.Evolution-alarm-notify.desktop     org.gnome.SettingsDaemon.Color.desktop org.gnome.SettingsDaemon.PrintNotifications.desktop     org.gnome.SettingsDaemon.Rfkill.desktop org.gnome.SettingsDaemon.Sharing.desktop     org.gnome.SettingsDaemon.Smartcard.desktop org.gnome.SettingsDaemon.UsbProtection.desktop     org.gnome.SettingsDaemon.Wacom.desktop org.gnome.SettingsDaemon.Wwan.desktop     org.gnome.Software.desktop sm.puri.Chatty-daemon.desktop; do
    printf '[Desktop Entry]
Hidden=true
' > "/etc/xdg/xrdp-autostart/autostart/$d"
  done

  [ -f /etc/xrdp/startwm.sh.orig ] || cp -a /etc/xrdp/startwm.sh /etc/xrdp/startwm.sh.orig
  cat << 'EOF' > /etc/xrdp/startwm.sh
#!/bin/sh
if test -r /etc/profile; then . /etc/profile; fi
if test -r ~/.profile; then . ~/.profile; fi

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
EOF
  chmod 755 /etc/xrdp/startwm.sh

  mkdir -p /home/droidian/.config/xfce4/xfconf/xfce-perchannel-xml
  cat << 'EOF' > /home/droidian/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-session.xml
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-session" version="1.0">
  <property name="general" type="empty">
    <property name="FailsafeSessionName" type="string" value="Failsafe"/>
    <property name="LockCommand" type="string" value=""/>
    <property name="SaveOnExit" type="bool" value="false"/>
  </property>
  <property name="startup" type="empty">
    <property name="ssh-agent" type="empty"><property name="enabled" type="bool" value="false"/></property>
    <property name="gpg-agent" type="empty"><property name="enabled" type="bool" value="false"/></property>
  </property>
</channel>
EOF
  chown -R droidian:droidian /home/droidian/.config/xfce4
  systemctl enable --now xrdp xrdp-sesman
  systemctl restart xrdp xrdp-sesman
fi

echo "Done! Reboot the phone to ensure all Phosh/GTK4 and cpufreq settings apply cleanly."
