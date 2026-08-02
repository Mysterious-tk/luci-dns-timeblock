include $(TOPDIR)/rules.mk

PKG_VERSION:=1.0.0
PKG_RELEASE:=3
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE NOTICE

LUCI_NAME:=luci-app-dns-timeblock
LUCI_TITLE:=Scheduled global DNS domain blocking
LUCI_DESCRIPTION:=A lightweight LuCI application for scheduling global dnsmasq domain blacklists.
LUCI_DEPENDS:=+luci-base +dnsmasq +jshn +rpcd-mod-ucode +ucode-mod-fs +ucode-mod-uci
LUCI_PKGARCH:=all
LUCI_URL:=https://github.com/toktc/luci-dns-timeblock
LUCI_MAINTAINER:=toktc tk

define Package/luci-app-dns-timeblock/conffiles
/etc/config/dns-timeblock
endef

define Build/Prepare/luci-app-dns-timeblock
	find $(PKG_BUILD_DIR)/htdocs $(PKG_BUILD_DIR)/root -type d \
		-exec chmod 0755 {} +
	find $(PKG_BUILD_DIR)/htdocs $(PKG_BUILD_DIR)/root -type f \
		-exec chmod 0644 {} +
	chmod 0755 \
		$(PKG_BUILD_DIR)/root/etc/init.d/dns-timeblock \
		$(PKG_BUILD_DIR)/root/etc/uci-defaults/90-dns-timeblock \
		$(PKG_BUILD_DIR)/root/usr/lib/dns-timeblock/common.sh \
		$(PKG_BUILD_DIR)/root/usr/sbin/dns-timeblock
endef

define Package/luci-app-dns-timeblock/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
chmod 0755 /etc/init.d/dns-timeblock \
	/usr/lib/dns-timeblock/common.sh \
	/usr/sbin/dns-timeblock 2>/dev/null
if [ -f /etc/uci-defaults/90-dns-timeblock ]; then
	/bin/sh /etc/uci-defaults/90-dns-timeblock
	rm -f /etc/uci-defaults/90-dns-timeblock
fi
rm -f /tmp/luci-indexcache.*
rm -rf /tmp/luci-modulecache/
/etc/init.d/rpcd reload 2>/dev/null || true
/etc/init.d/dns-timeblock restart 2>/dev/null || true
exit 0
endef

define Package/luci-app-dns-timeblock/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
/etc/init.d/dns-timeblock stop 2>/dev/null || true
/etc/init.d/dns-timeblock disable 2>/dev/null || true
exit 0
endef

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
