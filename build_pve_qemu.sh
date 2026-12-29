sudo apt-get update
sudo apt-get install -y libacl1-dev libaio-dev libattr1-dev libcap-ng-dev libcurl4-gnutls-dev libepoxy-dev libfdt-dev libgbm-dev libglusterfs-dev libgnutls28-dev libiscsi-dev libjpeg-dev libnuma-dev libpci-dev libpixman-1-dev libproxmox-backup-qemu0-dev librbd-dev libsdl1.2-dev libseccomp-dev libslirp-dev libspice-protocol-dev libspice-server-dev libsystemd-dev liburing-dev libusb-1.0-0-dev libusbredirparser-dev libvirglrenderer-dev meson python3-sphinx python3-sphinx-rtd-theme quilt xfslibs-dev
ls
df -h
git clone git://git.proxmox.com/git/pve-qemu.git
cd pve-qemu
git reset --hard 245689b9ae4120994de29b71595ea58abac06f3c
apt install devscripts -y
mk-build-deps --install
make
make clean
cp ../sedPatch-pve-qemu-kvm-anti-dection-intel.sh qemu/
cd qemu
chmod +x sedPatch-pve-qemu-kvm-anti-dection-intel.sh
bash sedPatch-pve-qemu-kvm-anti-dection-intel.sh
#patch -p1 < ../../qemu-acpi-pci-hardening-intel.patch || {
#    exit 1
#}
cp ../../smbios.h include/hw/firmware/smbios.h
cp ../../smbios.c hw/smbios/smbios.c
# === 集成 RTL8125 2.5GbE 网卡模拟 ===
if [ ! -f "../../rtl8125.c" ]; then
    exit 1
fi
cp ../../rtl8125.c hw/net/rtl8125.c
[ ! -f include/hw/core/qdev-properties.h ] && \
    sed -i 's|#include "hw/core/qdev-properties.h"|#include "hw/qdev-properties.h"|' hw/net/rtl8125.c
[ ! -f include/hw/pci/pci_device.h ] && \
    sed -i 's|#include "hw/pci/pci_device.h"|#include "hw/pci/pci.h"|' hw/net/rtl8125.c
# QEMU 10 起 include/sysemu/sysemu.h 更名为 include/system/system.h；
# PVE 9.2 (QEMU 9.2) 仍使用旧路径，需做兼容替换
if [ ! -f include/system/system.h ] && [ -f include/sysemu/sysemu.h ]; then
    sed -i 's|#include "system/system.h"|#include "sysemu/sysemu.h"|' hw/net/rtl8125.c
fi

MESON_SS=$(grep -oE '(system_ss|softmmu_ss)' hw/net/meson.build | head -1)
[ -z "$MESON_SS" ] && MESON_SS=system_ss

if ! grep -q "rtl8125.c" hw/net/meson.build; then
    sed -i "/rtl8139\.c')/a ${MESON_SS}.add(when: 'CONFIG_RTL8125_PCI_EXPRESS', if_true: files('rtl8125.c'))" hw/net/meson.build
    echo "  meson.build: 已插入 ${MESON_SS}.add(...rtl8125.c...)"
fi

if ! grep -q "config RTL8125_PCI_EXPRESS" hw/net/Kconfig; then
    cat >> hw/net/Kconfig <<'KCONFIG_EOF'

config RTL8125_PCI_EXPRESS
    bool
    default y if PCI_DEVICES || PCIE_DEVICES
    depends on PCI_EXPRESS && MSI_NONBROKEN
KCONFIG_EOF
fi
git add -N hw/net/rtl8125.c
git diff --submodule=diff > qemu-autoGenPatch.patch
git diff > qemu-autoGenPatch.patch
cp qemu-autoGenPatch.patch ../
cd ..
apt install devscripts -y
mk-build-deps --install
make
