#!/usr/bin/env bash
# Boots the official cloud image of the base system in QEMU, sets it up as a Stable user has it
# (base desktop and the published ChoutesOS look), then runs an ordinary system update from a
# repository holding the packages given (the desktop packages built by the CI and the theme
# packages), which must replace the upstream desktop packages. Then it logs a test user in
# and takes screenshots: the desktop, the desktop, taskbar and clock menus (no Edit Mode, no taskbar
# settings, no widget adding), Start and the tray, the same in Malay, and checks that nothing
# collects usage statistics. Only for testing: nothing is signed or published.
# Usage: vm.sh OUTPUT_DIRECTORY KEYRING_DIRECTORY PACKAGE_FILE...
set -u
out="$1"
keys="$2"
shift 2
W=1600
H=900
here="$(cd "$(dirname "$0")" && pwd)"
work=/tmp/vm
mkdir -p "${out}" "${work}"
q() { python3 "${here}/qmp.py" "$@"; }
vm() {
  ssh -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 \
    -i "${work}/key" -p 2222 tester@127.0.0.1 "$@"
}
session='export XDG_RUNTIME_DIR=/run/user/$(id -u) QT_QPA_PLATFORM=wayland DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$(id -u)/bus; export WAYLAND_DISPLAY=$(cd /run/user/$(id -u) && ls | grep -m1 -x "wayland-[0-9]");'
vs() { vm "${session} $1"; }
wait_ssh() {
  for _ in $(seq 1 120); do vm true 2> /dev/null && return 0; sleep 5; done
  echo "the VM did not answer"; tail -50 "${out}/serial-$1.log"; return 1
}
shot() { q shot "${out}/$1.png"; echo "screenshot $1"; }
start_vm() {
  local accel="-enable-kvm -cpu host"
  [[ -w /dev/kvm ]] || { accel="-accel tcg"; echo "no KVM, slow emulation"; }
  # shellcheck disable=SC2086
  qemu-system-x86_64 ${accel} -machine q35 -m 6144 -smp 4 \
    -drive "file=${work}/base.qcow2,if=virtio" -drive "file=${work}/seed.iso,if=virtio,format=raw" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22 \
    -vga none -device "virtio-vga,xres=${W},yres=${H}" -device qemu-xhci -device usb-tablet -device usb-mouse \
    -display none -qmp unix:/tmp/qmp.sock,server=on,wait=off \
    -serial "file:${out}/serial-$1.log" -daemonize
}
login() {
  for _ in $(seq 1 40); do vm 'pgrep -x plasmashell > /dev/null' && break; sleep 5; done
  vm 'pgrep -a plasmashell; pgrep -a kwin_wayland'
  sleep 40
}
menus() {
  local tag="$1"
  q move $((W / 2)) $((H / 3)); sleep 1
  shot "${tag}-1-desktop"
  q click right; sleep 3
  shot "${tag}-2-desktop-menu"
  q keys esc; sleep 2
  # The taskbar is one island in the middle of the bottom edge; positions are from its centre.
  q move $((W / 2 - 31)) $((H - 30)); sleep 1; q click right; sleep 3
  shot "${tag}-3-taskbar-menu"
  q keys esc; sleep 2
  q move $((W / 2 + 256)) $((H - 30)); sleep 1; q click right; sleep 3
  shot "${tag}-3b-clock-menu"
  q keys esc; sleep 2
  q move $((W / 2 - 321)) $((H - 30)); sleep 1; q click; sleep 4
  shot "${tag}-5-start"
  q keys esc; sleep 2
  q move $((W / 2 + 161)) $((H - 30)); sleep 1; q click; sleep 4
  shot "${tag}-6-tray"
  q keys esc; sleep 2
  q move $((W / 2)) $((H / 3)); sleep 1
  # The shortcut that used to open Edit Mode does nothing now.
  vs 'qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.setEditMode true; qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.editMode' || true
  sleep 3
  shot "${tag}-4-after-edit-mode-request"
}

ssh-keygen -q -t ed25519 -N '' -f "${work}/key"
cat > "${work}/user-data" <<CLOUD
#cloud-config
users:
  - name: tester
    shell: /bin/bash
    sudo: ALL=(ALL) NOPASSWD:ALL
    lock_passwd: true
    ssh_authorized_keys:
      - $(cat "${work}/key.pub")
CLOUD
echo "instance-id: desktop-test" > "${work}/meta-data"
cloud-localds "${work}/seed.iso" "${work}/user-data" "${work}/meta-data"
curl -fsSLo "${work}/base.qcow2" https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2
qemu-img resize -q "${work}/base.qcow2" 24G

echo "=== first boot: install"
start_vm 1
wait_ssh 1 || exit 1
scp -q -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i "${work}/key" -P 2222 \
  "$@" "${keys}/choutes.gpg" "${keys}/choutes-trusted" tester@127.0.0.1:
vm 'sudo pacman -Sy --noconfirm archlinux-keyring > /dev/null && sudo pacman -Su --noconfirm --needed \
  plasma-desktop plasma-workspace kwin sddm dolphin konsole breeze papirus-icon-theme inter-font noto-fonts \
  mesa kactivitymanagerd kglobalacceld qt6-tools kirigami-addons xdg-desktop-portal-kde plasma-nm networkmanager \
  plasma-pa pipewire-pulse wireplumber krunner kdeplasma-addons plasma-integration layer-shell-qt plasma5support \
  powerdevil > /tmp/pacman.log 2>&1; echo "base: $?"; tail -2 /tmp/pacman.log
  sudo pacman-key --add ~/choutes.gpg > /dev/null 2>&1
  while read -r line; do sudo pacman-key --lsign-key "${line%%:*}" > /dev/null 2>&1; done < ~/choutes-trusted
  # On installed systems the ChoutesOS repository comes before the base repositories (repo-priority),
  # which is what lets its packages take the place of base packages at a normal update.
  sudo sed -i "0,/^\[core\]/s//[choutes]\nServer = https:\/\/packages.choutes.com\/\$arch\n\n[core]/" /etc/pacman.conf
  # First the system as a Stable user has it today: the base desktop with the published ChoutesOS look.
  sudo pacman -Sy --noconfirm --needed choutes-wallpapers choutes-plasma-theme > /tmp/choutes.log 2>&1; echo "Stable look: $?"; tail -3 /tmp/choutes.log
  # Then an ordinary system update from a repository that holds the new packages, as the update will.
  sudo mkdir -p /srv/update && sudo cp ~/choutes-*.pkg.tar.zst /srv/update/ && sudo rm -f /srv/update/*-debug-*.pkg.tar.zst
  echo "--- packages in the update:"; ls /srv/update | grep -c pkg.tar.zst
  sudo repo-add -q /srv/update/update.db.tar.gz /srv/update/*.pkg.tar.zst
  sudo sed -i "0,/^\[choutes\]/s//[update]\nSigLevel = Optional TrustAll\nServer = file:\/\/\/srv\/update\n\n[choutes]/" /etc/pacman.conf
  grep "^\[" /etc/pacman.conf | tr "\n" " "; echo
  sudo pacman -Syu --noconfirm > /tmp/desktop.log 2>&1; echo "system update: $?"
  grep -E "^:: (Replace|.*conflict)|^error|^warning: .*(replac|conflict)" /tmp/desktop.log | head -20; tail -4 /tmp/desktop.log
  echo "--- left from the base desktop (should be none):"
  pacman -Qq kwin plasma-workspace plasma-desktop libplasma breeze breeze-cursors kscreenlocker kdecoration plasma-integration 2>/dev/null || true
  echo "--- ChoutesOS look now:"; pacman -Q choutes-plasma-theme choutes-shell choutes-terminal 2>&1
  pacman -Q | grep -E "^(choutes-desktop|kwin|plasma-workspace|libplasma|breeze) "
  echo "--- usage statistics:"; pacman -Qq | grep -i -E "userfeedback|telemetry|drkonqi" || echo none
  pacman -Qi kuserfeedback 2>/dev/null | grep -E "^(Required By|Optional For|Install Reason)"
  ldd /usr/bin/plasmashell | grep -i feedback || echo "plasmashell links no feedback library"
  ls /usr/lib/qt6/plugins/plasma/kcms/systemsettings/ | grep -i feedback || echo "no Feedback settings page"
  echo "--- names:"; plasmashell --help 2>/dev/null | sed -n 2p; kwin_wayland --help 2>/dev/null | sed -n 2p
  grep -h "^Name=" /usr/share/wayland-sessions/*.desktop
  sudo sed -i "s/^#ms_MY.UTF-8/ms_MY.UTF-8/" /etc/locale.gen && sudo locale-gen > /dev/null
  sudo timedatectl set-timezone Asia/Kuala_Lumpur
  printf "KWIN_COMPOSE=O2\n" | sudo tee -a /etc/environment > /dev/null
  sudo mkdir -p /etc/sddm.conf.d
  printf "[Autologin]\nUser=tester\nSession=plasma\n" | sudo tee /etc/sddm.conf.d/99-desktop-test.conf > /dev/null
  mkdir -p ~/.config
  printf "[KDE]\nLookAndFeelPackage=org.choutes.desktop\n" > ~/.config/kdeglobals
  printf "[Daemon]\nAutolock=false\nLockOnResume=false\n" > ~/.config/kscreenlockerrc
  sudo systemctl enable sddm NetworkManager 2> /dev/null; sudo systemctl set-default graphical.target 2> /dev/null'
vm 'sudo poweroff' || true
sleep 15

echo "=== second boot: English"
start_vm 2
wait_ssh 2 || exit 1
login
menus en
# Malay from the next start of the session, as after choosing it in Settings and logging in again.
vm 'printf "[Formats]\nLANG=ms_MY.UTF-8\n[Translations]\nLANGUAGE=ms\n" > ~/.config/plasma-localerc'
vm 'sudo poweroff' || true
sleep 15

echo "=== third boot: Malay"
start_vm 3
wait_ssh 3 || exit 1
login
vm 'echo "--- language of the session:"; cat ~/.config/plasma-localerc; tr "\0" "\n" < /proc/$(pgrep -xo plasmashell)/environ | grep -E "^(LANG|LANGUAGE|LC_[A-Z]+)="; ls /usr/share/locale/ms/LC_MESSAGES | grep -c -E "^plasma"; locale -a | grep -i ^ms; LANG=ms_MY.UTF-8 LANGUAGE=ms gettext -d plasma_applet_org.kde.plasma.systemtray "Status and Notifications"; echo; cat /etc/locale.conf; grep -s -h -E "LANG|LC_" /etc/environment ~/.config/plasma-workspace/env/* /etc/profile.d/*.sh | head' || true
menus ms
vm 'cat /tmp/pacman.log /tmp/desktop.log /tmp/choutes.log' > "${out}/install.log" 2> /dev/null
vm 'sudo poweroff' || true
echo "=== done"
