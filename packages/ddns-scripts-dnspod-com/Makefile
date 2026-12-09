#
# ddns-scripts-dnspod-com — DNSPod 国际站（dnspod.com）DDNS 更新脚本
#
# 为什么自带：官方 OpenWrt packages feed 的 ddns-scripts 只带
#   - ddns-scripts-dnspod      → dnspod.cn（国内站，dnsapi.cn v2 API）
#   - ddns-scripts-dnspod-v3   → dnspod.cn 腾讯云 v3 API（dnspod.tencentcloudapi.com）
# 两个都是国内站。国际站 dnspod.com（api.dnspod.com）的脚本官方没有，
# 这里从 immortalwrt/packages net/ddns-scripts_dnspod 拷入（GPLv2，作者 Small_5）。
#
# 装上后 ddns 服务里会多出 dnspod.com 这个 provider，配套三套脚本齐全：
#   dnspod.cn      → 国内站，login_token（ID,Token）认证
#   dnspod.cn-v3   → 腾讯云 API v3，SecretId/SecretKey + HMAC-SHA256 签名
#   dnspod.com     → 国际站，同上但走 api.dnspod.com
#
# 依赖说明：
#   +wget-ssl       脚本内部用的是 $WGET_SSL，官方 feed 里包名就是 wget-ssl
#   +ca-bundle      HTTPS 校验用；已开 ca-bundle 的固件不会重复装
#

include $(TOPDIR)/rules.mk

PKG_NAME:=ddns-scripts-dnspod-com
PKG_VERSION:=1.0.2
PKG_RELEASE:=2

PKG_LICENSE:=GPL-2.0
PKG_MAINTAINER:=Small_5

include $(INCLUDE_DIR)/package.mk

define Package/ddns-scripts-dnspod-com
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=IP Addresses and Names
  TITLE:=DDNS extension for DNSPod International (dnspod.com)
  PKGARCH:=all
  DEPENDS:=ddns-scripts +wget-ssl +ca-bundle
endef

define Package/ddns-scripts-dnspod-com/description
  Dynamic DNS Client update script for DNSPod International (dnspod.com).
  Complements the two scripts shipped by ddns-scripts itself, which only
  cover the Chinese site (dnspod.cn) and its Tencent Cloud API v3.
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/ddns-scripts-dnspod-com/install
	$(INSTALL_DIR) $(1)/usr/lib/ddns $(1)/usr/share/ddns/default
	$(INSTALL_BIN) $(CURDIR)/files/update_dnspod_com.sh $(1)/usr/lib/ddns
	$(INSTALL_DATA) $(CURDIR)/files/dnspod.com.json $(1)/usr/share/ddns/default
endef

# 卸载前先停掉 ddns，否则旧脚本被删后守护进程会一直报 update_script not found
define Package/ddns-scripts-dnspod-com/prerm
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] && /etc/init.d/ddns stop >/dev/null 2>&1
exit 0
endef

$(eval $(call BuildPackage,ddns-scripts-dnspod-com))
