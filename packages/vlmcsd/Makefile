#
# vlmcsd — KMS Emulator in C（Windows / Office 批量激活服务）
#
# 本目录由本仓库自带（vendored），不依赖外部 feed：
#   - lyq1996/rtl9617c-openwrt（官方 openwrt packages feed）没有 vlmcsd，
#     需要本地包才能编出来。
#   - crysister/rtl9617c-immortalwrt（immortalwrt packages feed）自带 net/vlmcsd，
#     diy-part1.sh 在那种情况下会跳过拷贝，避免同名包重复定义。
#
# 上游：https://github.com/Wind4/vlmcsd
# 版本钉在 svn1113（最后一次正式发布，2020-03-28），tarball 哈希已本地核对。
#
# ⚠ 与 immortalwrt 版本的差异：init 脚本**不使用 procd_add_jail**。
#   本机型的 generic 内核配置里 CONFIG_SECCOMP / CONFIG_NAMESPACES 都是关闭的
#   （见 target/linux/generic/config-6.18），ujail 在这种内核上起不来实例，
#   带 jail 的 init 会让 vlmcsd 静默不启动。这里用普通 procd 实例。
#

include $(TOPDIR)/rules.mk

PKG_NAME:=vlmcsd
PKG_VERSION:=svn1113
PKG_RELEASE:=6

PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/Wind4/vlmcsd/tar.gz/$(PKG_VERSION)?
PKG_HASH:=62f55c48f5de1249c2348ab6b96dabbe7e38899230954b0c8774efb01d9c42cc

PKG_LICENSE:=MIT
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=fuyumi <280604399@qq.com>

PKG_BUILD_PARALLEL:=1

include $(INCLUDE_DIR)/package.mk

define Package/vlmcsd
  SECTION:=net
  CATEGORY:=Network
  TITLE:=A KMS Emulator in C
  URL:=https://github.com/Wind4/vlmcsd
  DEPENDS:=+libpthread
endef

define Package/vlmcsd/description
  vlmcsd is a KMS Emulator in C. It lets a router act as a KMS server so that
  Windows and Office clients on the LAN can activate themselves.
endef

define Package/vlmcsd/conffiles
/etc/config/vlmcsd
/etc/vlmcsd.ini
endef

# 上游 tarball 里的顶层 Makefile 只是给 BSD make 转发到 gmake 的壳，
# 而且和 buildroot 的默认目标冲突，删掉让 OpenWrt 直接调用 GNUmakefile。
define Build/Prepare
	$(call Build/Prepare/Default)
	rm -f $(PKG_BUILD_DIR)/Makefile
endef

define Package/vlmcsd/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/bin/vlmcsd $(1)/usr/bin/vlmcsd

	$(INSTALL_DIR) $(1)/etc
	$(INSTALL_BIN) ./files/vlmcsd.ini $(1)/etc/vlmcsd.ini

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/vlmcsd.config $(1)/etc/config/vlmcsd

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/vlmcsd.init $(1)/etc/init.d/vlmcsd
endef

$(eval $(call BuildPackage,vlmcsd))
