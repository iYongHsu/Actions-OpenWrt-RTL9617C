#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part1.sh
# Description: RTL9617C OpenWrt DIY script part 1（在 feeds update 之前运行，cwd = openwrt 根目录）
#
# 本仓库（Actions-OpenWrt-RTL9617C）用途：
#   把 lyq1996/rtl9617c-openwrt（默认 refactor 分支）编成固件，内置常用插件组合：
#     - RTL9617C 全套原生 PON / PE / QoS-v2 / FXS / WFO（来自 feeds/rtl9617c）
#     - luci-app-frpc + frpc（官方 luci / packages feed）
#     - luci-app-zerotier（官方 OpenWrt luci 缺此包，从 immortalwrt/luci 稀疏拉取）+ zerotier（官方 packages feed）
#     - luci-app-homeproxy（官方 OpenWrt luci 缺此包，从 immortalwrt/homeproxy 拉取）+ sing-box（官方 packages feed）
#     - gecoosac + luci-app-gecoosac（laipeng668/luci-app-gecoosac）
#     - luci-app-passwall2 + xray-core（Openwrt-Passwall/openwrt-passwall2 + xiaorouji/openwrt-passwall-packages）
#     - luci-app-wechatpush（tty228/luci-app-wechatpush，微信/PushPlus/Telegram 推送）
#     - ddns-scripts + luci-app-ddns（官方 feeds）+ dnspod 三套更新脚本
#       （dnspod.cn / dnspod.cn-v3 官方 feed 自带，dnspod.com 由本仓库 packages/ 自带）
#     - vlmcsd + luci-app-vlmcsd（KMS 激活服务；vlmcsd 由本仓库 packages/ 自带，界面来自 immortalwrt/luci）
#
# ⚠ 目录名不能和任何在用 feed 里的包目录重名：
#   include/scan.awk 会把「与 feed 同名的本地包」从扫描列表里删掉，
#   结果是本地包被静默丢弃、改用 feed 版本。所以下面每个 clone 都用了
#   独一无二的目录名，并在末尾做了存在性校验。
#

set -o pipefail

echo "=========================================="
echo "拉取可选插件 (diy-part1.sh - RTL9617C)"
echo "=========================================="

# 修复旧版 crysister 上游 image/Makefile 中的包名拼写错误：
# net/conntrack-tools 只产出 conntrack / conntrackd，没有名为 conntrack-tools 的包，
# 在 PER_DEVICE_ROOTFS=y 下会导致最后 apk 组装 rootfs 报 "conntrack-tools (no such package)"。
# ⚠ 上游在 d9d93162b 把 target/linux/rtl9617c 改名为 target/linux/taurus，
#   这里同时检查两个路径（新上游已无此拼写错误，属防回归兼容）。
for IMG_MK in target/linux/rtl9617c/image/Makefile target/linux/taurus/image/Makefile; do
  if [ -f "$IMG_MK" ] && grep -qw 'conntrack-tools' "$IMG_MK"; then
    sed -i 's/\bconntrack-tools\b/conntrack/g' "$IMG_MK"
    echo "✅ 已修正 $IMG_MK 中的 conntrack-tools -> conntrack"
  fi
done

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

clone() {  # clone <url> <dir> [branch]
  local url="$1" dir="$2" br="$3"
  [ -d "$dir" ] && { echo "已存在，跳过: $dir"; return 0; }
  echo "--- git clone $url -> $dir ---"
  if [ -n "$br" ]; then
    git clone --depth 1 -b "$br" "$url" "$dir" 2>&1 | tail -3
  else
    git clone --depth 1 "$url" "$dir" 2>&1 | tail -3
  fi
  if [ -d "$dir" ]; then
    echo "✅ 克隆成功: $dir"
    return 0
  fi
  echo "::error::克隆失败: $url"
  return 1
}

# ---------------------------------------------------------
# FTTR feeds（设备：天邑 TYFZA1 / RTL9617C）
#
# 1) fengUi/PonWRT-TYFZA1-FTTR：只保留 tyfza1-fttr-olt（当前默认关闭，
#    留着方便切换）。它与下面两个包都会装 luci-app-fttr.json，不能同时开；
#    其余 4 个目录要么不是独立 OpenWrt 包，要么与新 feed 同名，全部清掉。
# 2) LazuliKao/openwrt-fttr @ feat/tianyi-tyfza1：Rust 后端 + TYFZA1 FPGA 驱动
# 3) crysister/luci-app-rtl9617c-fttr @ package：配套 LuCI 控制中心
# 这两个分支正是 crysister/rtl9617c-packages 里的子模块指向版本。
# ---------------------------------------------------------
FTTR_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr-feed"
if [ ! -d "$FTTR_FEED" ]; then
  if ! clone https://github.com/fengUi/PonWRT-TYFZA1-FTTR.git "$FTTR_FEED" main; then
    echo "::error::FTTR feed 源码拉取失败"
    exit 1
  fi
fi
if [ -d "$FTTR_FEED/fttr" ]; then
  rm -rf "$FTTR_FEED/fttr/luci-app-fttr-src" \
         "$FTTR_FEED/fttr/tyfza1-fttr-ni" \
         "$FTTR_FEED/fttr/luci-app-fttr" \
         "$FTTR_FEED/fttr/openwrt-fttr"
  if ! grep -q 'src-link fttr ' feeds.conf.default; then
    echo "src-link fttr $FTTR_FEED/fttr" >> feeds.conf.default
    echo "✅ 已追加 FTTR feed: $FTTR_FEED/fttr"
  fi
  echo "   FTTR 可用包: $(find "$FTTR_FEED/fttr" -mindepth 1 -maxdepth 1 -type d -printf '%f ' 2>/dev/null)"
else
  echo "::error::$FTTR_FEED/fttr 不存在，FTTR feed 未添加"
  exit 1
fi

FTTR_CORE_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr_core-feed"
# 上游 rtl9617c-packages 已把 openwrt-fttr 子模块分支从 feat/tianyi-tyfza1
# 切到 main（TYFZA1 优化已合入 main 并带安全加固），这里跟随保持一致。
if ! clone https://github.com/LazuliKao/openwrt-fttr.git "$FTTR_CORE_FEED" main; then
  echo "::error::openwrt-fttr (main) 拉取失败"
  exit 1
fi
if [ -f "$FTTR_CORE_FEED/fttr/Makefile" ] && [ -f "$FTTR_CORE_FEED/tyfza1-cane-fpga/Makefile" ]; then
  if ! grep -q 'src-link fttr_core ' feeds.conf.default; then
    echo "src-link fttr_core $FTTR_CORE_FEED" >> feeds.conf.default
    echo "✅ 已追加 FTTR core feed: $FTTR_CORE_FEED"
  fi
else
  echo "::error::openwrt-fttr 缺少 fttr/Makefile 或 tyfza1-cane-fpga/Makefile"
  exit 1
fi

FTTR_LUCI_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr_luci-feed"
if ! clone https://github.com/crysister/luci-app-rtl9617c-fttr.git "$FTTR_LUCI_FEED" package; then
  echo "::error::luci-app-rtl9617c-fttr (package) 拉取失败"
  exit 1
fi
if [ -f "$FTTR_LUCI_FEED/Makefile" ]; then
  if ! grep -q 'src-link fttr_luci ' feeds.conf.default; then
    echo "src-link fttr_luci $FTTR_LUCI_FEED" >> feeds.conf.default
    echo "✅ 已追加 FTTR LuCI feed: $FTTR_LUCI_FEED"
  fi
else
  echo "::error::$FTTR_LUCI_FEED/Makefile 不存在"
  exit 1
fi

# ---------------------------------------------------------
# IPK/APK 安装器 feed（dhxdltx/IPK-installer）
# 顶层就是标准 OpenWrt 包目录，直接 src-git 接入即可；feed 名只能用 \w，
# 用下划线不用连字符，否则 scripts/feeds 解析 feeds.conf.default 会报语法错。
# 三个包：luci-app-pkg-installer -> pkg-installer -> pkg-installer-apk。
# ---------------------------------------------------------
if ! grep -q 'src-git ipk_installer ' feeds.conf.default; then
  echo "src-git ipk_installer https://github.com/dhxdltx/IPK-installer.git" >> feeds.conf.default
  echo "✅ 已追加 IPK 安装器 feed: ipk_installer"
fi

# ---------------------------------------------------------
# 插件开关
# ---------------------------------------------------------
ADD_GECOOSAC=true       # gecoosac + luci-app-gecoosac：集客 AC 控制器（JS 增强版）
ADD_HOMEPROXY=true      # luci-app-homeproxy（若上游 feeds 已用 immortalwrt/luci 则自动跳过防撞车）
ADD_ZEROTIER_LUCI=true  # luci-app-zerotier（若上游 feeds 已用 immortalwrt/luci 则自动跳过防撞车）

ADD_PASSWALL2=true      # luci-app-passwall2 + xray-core + 全套内核（替代 homeproxy 之外的另一套代理方案）
ADD_WECHATPUSH=true     # luci-app-wechatpush：微信 / PushPlus / Telegram / WxPusher 推送
ADD_DDNS_DNSPOD=true    # luci-app-ddns + ddns-scripts + dnspod 三套脚本（dnspod.cn / v3 / dnspod.com）
ADD_VLMCSD=true         # vlmcsd + luci-app-vlmcsd：KMS 激活服务（Windows / Office）
ADD_AUTOCORE=true       # autocore：LuCI 首页 Architecture 行显示 SoC 温度（/sbin/cpuinfo）

ADD_OPENCLASH=false     # luci-app-openclash ⚠ 依赖 Ruby/Rust，编译极慢
ADD_MOSDNS=false        # luci-app-mosdns
ADD_LUCKY=false         # luci-app-lucky（DDNS + socat）

USES_IMMORTAL_LUCI=false
if [ -f feeds.conf.default ] && grep -qi 'immortalwrt/luci' feeds.conf.default; then
  USES_IMMORTAL_LUCI=true
  echo "ℹ️ 检测到上游 feeds 使用 immortalwrt/luci（自带 homeproxy / zerotier LuCI）"
fi

# ---------------------------------------------------------
# homeproxy（immortalwrt/homeproxy：UI + 守护进程，依赖 +sing-box）
# Makefile 原生使用 include $(TOPDIR)/feeds/luci/luci.mk，可直接放 package/custom
# ---------------------------------------------------------
if [ "$ADD_HOMEPROXY" = "true" ]; then
  if [ "$USES_IMMORTAL_LUCI" = "true" ]; then
    echo "⏭️ 跳过 clone homeproxy（immortalwrt/luci feed 已自带，避免重名包冲突）"
  else
    if ! clone https://github.com/immortalwrt/homeproxy "$PKG_DIR/luci-app-homeproxy" master; then
      echo "::error::luci-app-homeproxy 拉取失败，后续 defconfig 会静默剔除该包"
      exit 1
    fi
    if [ ! -f "$PKG_DIR/luci-app-homeproxy/Makefile" ]; then
      echo "::error::$PKG_DIR/luci-app-homeproxy/Makefile 不存在，包无法被索引"
      exit 1
    fi
    rm -rf "$PKG_DIR/luci-app-homeproxy/.git"
    echo "✅ 已就绪: luci-app-homeproxy"
  fi
fi

# ---------------------------------------------------------
# luci-app-zerotier（官方 OpenWrt luci 无此包，从 immortalwrt/luci 稀疏拉取）
# ⚠ 必须将 Makefile 里的 `include ../../luci.mk` 改为 `include $(TOPDIR)/feeds/luci/luci.mk`
# ---------------------------------------------------------
if [ "$ADD_ZEROTIER_LUCI" = "true" ]; then
  if [ "$USES_IMMORTAL_LUCI" = "true" ]; then
    echo "⏭️ 跳过 clone luci-app-zerotier（immortalwrt/luci feed 已自带，避免重名包冲突）"
  else
    ZT_TMP="$(mktemp -d)/immortal-luci"
    echo "--- sparse clone immortalwrt/luci applications/luci-app-zerotier ---"
    if git clone --depth 1 --filter=blob:none --sparse -b master https://github.com/immortalwrt/luci "$ZT_TMP" 2>&1 | tail -3 \
       && git -C "$ZT_TMP" sparse-checkout set applications/luci-app-zerotier \
       && [ -f "$ZT_TMP/applications/luci-app-zerotier/Makefile" ]; then
      rm -rf "$PKG_DIR/luci-app-zerotier"
      cp -r "$ZT_TMP/applications/luci-app-zerotier" "$PKG_DIR/luci-app-zerotier"
      sed -i 's|include \.\./\.\./luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|' "$PKG_DIR/luci-app-zerotier/Makefile"
      if grep -q '\.\./\.\./luci\.mk' "$PKG_DIR/luci-app-zerotier/Makefile"; then
        echo "::error::luci-app-zerotier Makefile 里的 ../../luci.mk 替换失败"
        exit 1
      fi
      echo "✅ 已就绪: luci-app-zerotier（luci.mk 路径已修正）"
    else
      echo "::error::luci-app-zerotier 拉取失败"
      rm -rf "$ZT_TMP"
      exit 1
    fi
    rm -rf "$ZT_TMP"
  fi
fi

# ---------------------------------------------------------
# openclash
# ---------------------------------------------------------
if [ "$ADD_OPENCLASH" = "true" ]; then
  echo "::warning::OpenClash 会触发 Ruby/Rust 编译，耗时极长"
  clone https://github.com/vernesong/OpenClash "$PKG_DIR/OpenClash" master
  mv "$PKG_DIR/OpenClash/luci-app-openclash" "$PKG_DIR/luci-app-openclash" 2>/dev/null
  rm -rf "$PKG_DIR/OpenClash"
fi

# ---------------------------------------------------------
# mosdns
# ---------------------------------------------------------
if [ "$ADD_MOSDNS" = "true" ]; then
  MD_TMP="$(mktemp -d)/mosdns"
  if clone https://github.com/sbwml/luci-app-mosdns "$MD_TMP" v5 \
     && [ -f "$MD_TMP/luci-app-mosdns/Makefile" ]; then
    rm -rf "$PKG_DIR/luci-app-mosdns" "$PKG_DIR/geo2txt"
    cp -r "$MD_TMP/luci-app-mosdns" "$PKG_DIR/"
    if [ -f "$MD_TMP/geo2txt/Makefile" ]; then
      cp -r "$MD_TMP/geo2txt" "$PKG_DIR/"
      echo "✅ 已拷贝: geo2txt（luci-app-mosdns 依赖）"
    fi
    echo "✅ 已拷贝: luci-app-mosdns（本体用 feeds）"
  else
    echo "::error::luci-app-mosdns 拉取失败或结构变化"
  fi
  rm -rf "$MD_TMP"
fi

# --- lucky ---
if [ "$ADD_LUCKY" = "true" ]; then
  clone https://github.com/sirpdboy/luci-app-lucky "$PKG_DIR/luci-app-lucky" main
fi

# ---------------------------------------------------------
# passwall2（luci-app-passwall2 + 全部代理内核）
#
# 两个仓库分工：
#   Openwrt-Passwall/openwrt-passwall2   → 只有 luci-app-passwall2（界面 + 脚本）
#   xiaorouji/openwrt-passwall-packages  → 它依赖的内核包（xray-core / chinadns-ng /
#                                          tcping / geoview / shadowsocks-rust …）
#
# ⚠ 必须删掉与官方 feed 目录同名的子包（2026-12-08 实测踩坑）：
#
#   include/scan.awk 对「本地目录名 == feed 目录名」的包会做两件事：
#     1) 把它写进 OVERRIDELIST（标记 override），**仍然参与扫描**
#     2) 同时在 FEEDS 里保留 feed 那份
#   而 scripts/feeds 安装时会打 "WARNING: Not overriding core package 'sing-box';
#   use -f to force" —— 即**拒绝**用本地版覆盖 feed 版。
#
#   两者叠加的后果是：kconfig 里 Package/sing-box 的最终定义取自**本地那份**
#   （passwall-packages 的 sing-box 只有完整版，没有 tiny 变体），
#   而 feed 那份的 sing-box-tiny 符号就此消失。表现为：
#     - CONFIG_PACKAGE_sing-box 被 passwall 的 +sing-box 依赖点亮 → 启用
#     - CONFIG_PACKAGE_sing-box-tiny 符号不存在 → 被 defconfig 静默剔除
#   于是「校验关键包」同时报 sing-box 不该启用、sing-box-tiny 没生效。
#
#   所以这里把 5 个与官方 feed 同名的目录**直接删掉**，只用 feed 版：
#     sing-box        → feed 版带 tiny 变体，homeproxy 要用
#     smartdns        → feed 版，passwall 只是可选依赖
#     microsocks      → feed 版
#     xray-core       → feed 版与 passwall 版同为 26.11.9，包名一致
#     v2ray-geodata   → feed 版同样提供 v2ray-geoip / v2ray-geosite
#   其余（chinadns-ng / tcping / geoview / shadowsocks-rust / shadowsocksr-libev /
#   simple-obfs / v2ray-plugin / dns2socks / ipt2socks / naiveproxy / shadow-tls /
#   hysteria / xray-plugin）feed 没有，保留本地版。
# ---------------------------------------------------------
if [ "$ADD_PASSWALL2" = "true" ]; then
  if ! clone https://github.com/Openwrt-Passwall/openwrt-passwall2.git \
             "$PKG_DIR/openwrt-passwall2" main; then
    echo "::error::openwrt-passwall2 拉取失败"
    exit 1
  fi
  if [ ! -f "$PKG_DIR/openwrt-passwall2/luci-app-passwall2/Makefile" ]; then
    echo "::error::$PKG_DIR/openwrt-passwall2/luci-app-passwall2/Makefile 不存在，上游结构可能变了"
    exit 1
  fi
  rm -rf "$PKG_DIR/openwrt-passwall2/.git"
  echo "✅ 已就绪: luci-app-passwall2"

  if ! clone https://github.com/xiaorouji/openwrt-passwall-packages.git \
             "$PKG_DIR/openwrt-passwall-packages" main; then
    echo "::error::openwrt-passwall-packages 拉取失败"
    exit 1
  fi
  rm -rf "$PKG_DIR/openwrt-passwall-packages/.git"

  # 删掉与官方 feed 同名的子包，避免 override 标记与 feed 版并存导致符号丢失
  for d in sing-box smartdns microsocks xray-core v2ray-geodata; do
    if [ -d "$PKG_DIR/openwrt-passwall-packages/$d" ]; then
      rm -rf "$PKG_DIR/openwrt-passwall-packages/$d"
      echo "   ↩ 已移除 passwall 版 $d（改用官方 feed 版）"
    fi
  done

  echo "✅ 已就绪: openwrt-passwall-packages（$(find "$PKG_DIR/openwrt-passwall-packages" -mindepth 2 -maxdepth 2 -name Makefile | wc -l) 个内核包）"
fi

# ---------------------------------------------------------
# luci-app-wechatpush（tty228：微信 / PushPlus / Telegram / WxPusher 推送）
#
# 依赖 +iputils-arping +curl +jq +bash +luci-lua-runtime，全部在官方 feeds 里。
# 三个可选功能（流量统计 / 磁盘信息 / 主机信息）默认关闭，它们各自需要的
# wrtbwmon / lsblk / smartmontools / openssh 不写进 config，因此不会被拉起。
#
# ⚠ 目录名必须叫 luci-app-wechatpush-tty228，不能叫 luci-app-wechatpush：
#   上游 feeds.conf.default 里的 kenzok8 feed 也有个目录叫 luci-app-wechatpush
#   （但它 PKG_NAME 是 luci-app-serverchan，是个完全不同的包）。
#   include/scan.awk 按**目录名**去重，同名会让本地包被静默丢弃，
#   结果 luci-app-wechatpush 根本没编出来。改目录名后不冲突，
#   再用 LUCI_NAME 把包名/中文包名固定回 luci-app-wechatpush。
# ---------------------------------------------------------
if [ "$ADD_WECHATPUSH" = "true" ]; then
  WP_DIR="$PKG_DIR/luci-app-wechatpush-tty228"
  if ! clone https://github.com/tty228/luci-app-wechatpush.git "$WP_DIR" master; then
    echo "::error::luci-app-wechatpush 拉取失败"
    exit 1
  fi
  if [ ! -f "$WP_DIR/Makefile" ]; then
    echo "::error::$WP_DIR/Makefile 不存在，上游结构可能变了"
    exit 1
  fi
  rm -rf "$WP_DIR/.git"

  # 把包名与 LuCI 名钉死，避免随目录名漂移
  # （LUCI_NAME 决定 i18n 包名 luci-i18n-<basename>-zh-cn）
  if ! grep -q '^LUCI_NAME:=' "$WP_DIR/Makefile"; then
    sed -i 's|^include \$(TOPDIR)/rules.mk$|include $(TOPDIR)/rules.mk\n\nLUCI_NAME:=luci-app-wechatpush|' \
      "$WP_DIR/Makefile"
  fi
  if ! grep -q '^PKG_NAME:=luci-app-wechatpush$' "$WP_DIR/Makefile" \
     || ! grep -q '^LUCI_NAME:=luci-app-wechatpush$' "$WP_DIR/Makefile"; then
    echo "::error::luci-app-wechatpush Makefile 的 PKG_NAME / LUCI_NAME 未能固定为 luci-app-wechatpush"
    grep -nE '^(PKG_NAME|LUCI_NAME)' "$WP_DIR/Makefile" | sed 's/^/::error::  /'
    exit 1
  fi
  echo "✅ 已就绪: luci-app-wechatpush（目录 $WP_DIR，包名已固定）"

  # -------------------------------------------------------
  # 应用上游 PR #419：避免定时推送时重启 cron
  #
  # https://github.com/tty228/luci-app-wechatpush/pull/419
  #
  # 问题：wechatpush 的 send 在 read_config() 里调用 cron()，而 cron()
  # 会先 /etc/init.d/cron stop 再 start。新版 procd（openwrt/procd@2de3d0e2fdcf，
  # ImmortalWrt 56d9cd66a8ec）会在服务退出时清理同一 cgroup 的剩余进程，
  # 定时推送脚本正属于 cron 的 cgroup → stop 时被一起杀掉，执行不到 start。
  # 表现为推送中断、cron 服务停止、其他系统计划任务也不再执行。
  #
  # 本固件是 ImmortalWrt 内核 + 新版 procd，正好命中该缺陷。
  #
  # 判定是否还需要打补丁（三种情况，任一成立就跳过）：
  #   1. 源码里 read_config() 已不再含裸 cron   → 上游已合并
  #   2. main() 里已有 silent_run cron          → 上游已合并（同上，双保险）
  #   3. GitHub API 报告该 PR 已 merged          → 上游已合并
  # 这样上游合并后本补丁会自动失效，不会重复应用、也不会因上下文变化报错。
  # -------------------------------------------------------
  WP_SCRIPT="$WP_DIR/root/usr/share/wechatpush/wechatpush"
  WP_PATCH="${GITHUB_WORKSPACE:-$PWD}/patches/wechatpush-pr419-cron-scheduled-send.patch"

  if [ ! -f "$WP_SCRIPT" ]; then
    echo "::warning::未找到 $WP_SCRIPT，跳过 PR #419 补丁"
  else
    wp_already_merged=false

    # 判定 1/2：看源码内容。
    # 注意这可能是「上游已合并」，也可能是「本脚本上一次已经打过补丁」
    # （重复执行 diy-part1.sh 时会走这里），两种情况都应当跳过。
    if ! sed -n '/^read_config()/,/^}/p' "$WP_SCRIPT" | grep -qE '^[[:space:]]*cron[[:space:]]*$'; then
      wp_already_merged=true
      echo "ℹ️ read_config() 里已无 cron 调用（上游已合并，或本补丁此前已应用）"
    elif grep -q 'silent_run cron' "$WP_SCRIPT"; then
      wp_already_merged=true
      echo "ℹ️ main() 里已有 silent_run cron（上游已合并，或本补丁此前已应用）"
    fi

    # 判定 3：查 PR 状态（网络失败不算合并，继续按未合并处理）
    if [ "$wp_already_merged" != "true" ]; then
      pr_state="$(curl -fsSL --max-time 20 \
        -H 'Accept: application/vnd.github+json' \
        "https://api.github.com/repos/tty228/luci-app-wechatpush/pulls/419" 2>/dev/null \
        | tr -d '\n' | sed -n 's/.*"merged"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p')"
      case "$pr_state" in
        true)
          wp_already_merged=true
          echo "ℹ️ GitHub API 报告 PR #419 已合并，跳过补丁"
          ;;
        false)
          echo "ℹ️ GitHub API 报告 PR #419 仍处于未合并状态"
          ;;
        *)
          echo "::warning::无法获取 PR #419 状态（网络或速率限制），按未合并处理"
          ;;
      esac
    fi

    if [ "$wp_already_merged" = "true" ]; then
      echo "⏭️ 跳过 PR #419 补丁（上游已包含该修复）"
    elif [ ! -f "$WP_PATCH" ]; then
      echo "::error::$WP_PATCH 不存在，wechatpush 定时推送会误杀 cron"
      exit 1
    else
      echo "--- 应用 PR #419 补丁（cron 计划任务注册移到服务启动）---"

      # ⚠ 不能直接在 $WP_DIR 里 `git apply`：
      #   本脚本的 cwd 是 openwrt/（一个 git 仓库），而 $WP_DIR 是它下面的
      #   package/custom/...。git apply 会向上找到 openwrt/.git，按**父仓库
      #   根目录**解析补丁里的路径，于是找不到 root/usr/share/... 就静默跳过，
      #   返回 0 但文件根本没改（2026-12-09 run 48255006816 就是这样失败的：
      #   --check 通过、apply "成功"，随后校验发现 cron 仍在，构建中断）。
      #
      #   解决办法：在 $WP_DIR 里临时 git init，让补丁路径以该目录为根解析；
      #   打完立刻删掉这个 .git，避免污染外层仓库与 feeds 扫描。
      WP_GIT_TMP=""
      if [ ! -d "$WP_DIR/.git" ]; then
        git -C "$WP_DIR" init -q . 2>/dev/null && WP_GIT_TMP="$WP_DIR/.git"
      fi
      wp_apply_cleanup() {
        [ -n "$WP_GIT_TMP" ] && rm -rf "$WP_GIT_TMP"
        WP_GIT_TMP=""
      }

      if ! git -C "$WP_DIR" apply --check -p1 "$WP_PATCH" 2>/dev/null; then
        wp_apply_cleanup
        echo "::error::PR #419 补丁无法应用，上游脚本结构可能已变化"
        echo "::error::补丁: $WP_PATCH"
        echo "::error::目标: $WP_SCRIPT"
        exit 1
      fi
      if ! git -C "$WP_DIR" apply -p1 "$WP_PATCH"; then
        wp_apply_cleanup
        echo "::error::PR #419 补丁应用失败"
        exit 1
      fi
      wp_apply_cleanup

      # 应用后校验：必须真的落到目标文件上（防止再次出现"返回 0 但没改"）
      if sed -n '/^read_config()/,/^}/p' "$WP_SCRIPT" | grep -qE '^[[:space:]]*cron[[:space:]]*$'; then
        echo "::error::补丁已应用但 read_config() 里仍有 cron 调用"
        echo "::error::目标文件: $WP_SCRIPT"
        exit 1
      fi
      if ! grep -q 'silent_run cron' "$WP_SCRIPT"; then
        echo "::error::补丁已应用但 main() 里没有 silent_run cron"
        echo "::error::目标文件: $WP_SCRIPT"
        exit 1
      fi
      echo "✅ PR #419 补丁已应用（cron 不再从定时推送中重启）"
    fi
  fi
fi

# ---------------------------------------------------------
# DDNS + dnspod 三套更新脚本
#
# 基础包 ddns-scripts / ddns-scripts-services 与官方 dnspod 扩展
# （ddns-scripts-dnspod = dnspod.cn v2 API、ddns-scripts-dnspod-v3 = 腾讯云 v3 API）
# 都在官方 packages feed 里，不需要克隆，只要在 config 里选上。
#
# 官方 feed 缺的是 dnspod.com（国际站 API），由本仓库自带
# packages/ddns-scripts-dnspod-com 拷进去（脚本源自 immortalwrt/packages
# net/ddns-scripts_dnspod，GPLv2）。
# ---------------------------------------------------------
if [ "$ADD_DDNS_DNSPOD" = "true" ]; then
  DNSPOD_SRC="${GITHUB_WORKSPACE:-$PWD}/packages/ddns-scripts-dnspod-com"
  if [ ! -f "$DNSPOD_SRC/Makefile" ]; then
    echo "::error::$DNSPOD_SRC/Makefile 不存在（仓库自带的 dnspod.com 脚本缺失）"
    exit 1
  fi
  # ⚠ 目录名用 ddns-scripts-dnspod-com-local，不能用 ddns-scripts-dnspod-com：
  #   本包与 immortalwrt/packages 的 net/ddns-scripts_dnspod **包名相同**
  #   （那边 PKG_NAME 也是 ddns-scripts-dnspod-com，只是目录名不同）。
  #   在 crysister/rtl9617c-immortalwrt 源码下两者都会进扫描列表，
  #   同时提供 Package/ddns-scripts-dnspod-com 会重复定义、互相覆盖。
  #   用不同目录名 + diy-part2.sh 里的去重判断解决（feed 有就用 feed 的）。
  rm -rf "$PKG_DIR/ddns-scripts-dnspod-com-local"
  cp -r "$DNSPOD_SRC" "$PKG_DIR/ddns-scripts-dnspod-com-local"
  chmod +x "$PKG_DIR/ddns-scripts-dnspod-com-local"/files/update_dnspod_com.sh
  echo "✅ 已就绪: ddns-scripts-dnspod-com-local（dnspod.com 更新脚本）"
fi

# ---------------------------------------------------------
# vlmcsd（KMS 激活服务）+ luci-app-vlmcsd（界面）
#
# vlmcsd 本体：本仓库自带 packages/vlmcsd（上游 Wind4/vlmcsd svn1113）。
#   为什么自带：官方 openwrt packages feed 没有这个包，必须本地提供。
#   自带版本的 init 是普通 procd 实例，**不用 procd_add_jail** ——
#   本机型 generic 内核配置里 CONFIG_SECCOMP / CONFIG_NAMESPACES 都是关闭的
#   （target/linux/generic/config-6.18），ujail 在这种内核上起不来实例，
#   带 jail 的 init 会让 vlmcsd 静默不启动。
#
# ⚠ 目录名必须叫 vlmcsd-local，不能叫 vlmcsd：
#   若源码是 crysister/rtl9617c-immortalwrt，其 packages feed 自带
#   net/vlmcsd，include/scan.awk 按目录名去重 → 本地包被静默丢弃、
#   改用 feed 版（带 procd_add_jail，本机型内核上起不来）。
#   改目录名后两个包都能被扫描到，由 Kconfig 二选一（见 diy-part2.sh 的说明）。
#   由于两个源都会提供包名 vlmcsd，diy-part2.sh 会把 feed 版 init 的
#   procd_add_jail 去掉，保证无论哪个胜出都能正常启动。
# ---------------------------------------------------------
if [ "$ADD_VLMCSD" = "true" ]; then
  VLMCSD_SRC="${GITHUB_WORKSPACE:-$PWD}/packages/vlmcsd"
  if [ ! -f "$VLMCSD_SRC/Makefile" ]; then
    echo "::error::$VLMCSD_SRC/Makefile 不存在（仓库自带的 vlmcsd 缺失）"
    exit 1
  fi
  rm -rf "$PKG_DIR/vlmcsd-local"
  cp -r "$VLMCSD_SRC" "$PKG_DIR/vlmcsd-local"
  chmod +x "$PKG_DIR/vlmcsd-local"/files/vlmcsd.init
  echo "✅ 已就绪: vlmcsd（自带版本，目录 vlmcsd-local，init 无 ujail）"

  # 界面：官方 openwrt luci feed 没有 luci-app-vlmcsd，从 immortalwrt/luci 稀疏拉取。
  # 用 JS 版（htdocs/luci-static/resources/view），不依赖 luci-compat 的 CBI。
  # 同理避开目录名 luci-app-vlmcsd：immortalwrt/luci 里有同名目录，
  # 但那种情况 USES_IMMORTAL_LUCI=true，本分支不会执行。
  if [ "$USES_IMMORTAL_LUCI" = "true" ]; then
    echo "⏭️ 跳过 clone luci-app-vlmcsd（immortalwrt/luci feed 已自带）"
  else
    VM_TMP="$(mktemp -d)/immortal-luci-vlmcsd"
    echo "--- sparse clone immortalwrt/luci applications/luci-app-vlmcsd ---"
    if git clone --depth 1 --filter=blob:none --sparse -b master \
         https://github.com/immortalwrt/luci "$VM_TMP" 2>&1 | tail -3 \
       && git -C "$VM_TMP" sparse-checkout set applications/luci-app-vlmcsd \
       && [ -f "$VM_TMP/applications/luci-app-vlmcsd/Makefile" ]; then
      rm -rf "$PKG_DIR/luci-app-vlmcsd"
      cp -r "$VM_TMP/applications/luci-app-vlmcsd" "$PKG_DIR/luci-app-vlmcsd"
      sed -i 's|include \.\./\.\./luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|' \
        "$PKG_DIR/luci-app-vlmcsd/Makefile"
      if grep -q '\.\./\.\./luci\.mk' "$PKG_DIR/luci-app-vlmcsd/Makefile"; then
        echo "::error::luci-app-vlmcsd Makefile 里的 ../../luci.mk 替换失败"
        exit 1
      fi
      echo "✅ 已就绪: luci-app-vlmcsd（luci.mk 路径已修正）"
    else
      echo "::error::luci-app-vlmcsd 拉取失败"
      rm -rf "$VM_TMP"
      exit 1
    fi
    rm -rf "$VM_TMP"
  fi
fi

# ---------------------------------------------------------
# gecoosac（集客 AC 控制器，laipeng668 的 JS 增强版）
# ---------------------------------------------------------
if [ "$ADD_GECOOSAC" = "true" ]; then
  GECO_TMP="$(mktemp -d)/gecoosac"
  if clone https://github.com/laipeng668/luci-app-gecoosac "$GECO_TMP" main \
     && [ -f "$GECO_TMP/gecoosac/Makefile" ] \
     && [ -f "$GECO_TMP/luci-app-gecoosac/Makefile" ] \
     && [ -f "$GECO_TMP/LICENSE" ]; then
    rm -rf "$PKG_DIR/gecoosac" "$PKG_DIR/luci-app-gecoosac"
    cp -r "$GECO_TMP/gecoosac" "$PKG_DIR/"
    cp -r "$GECO_TMP/luci-app-gecoosac" "$PKG_DIR/"

    cp -f "$GECO_TMP/LICENSE" "$PKG_DIR/gecoosac/LICENSE"
    sed -i 's|\.\./LICENSE|$(CURDIR)/LICENSE|' "$PKG_DIR/gecoosac/Makefile"
    if grep -q '\.\./LICENSE' "$PKG_DIR/gecoosac/Makefile"; then
      echo "::error::gecoosac Makefile 里的 ../LICENSE 没替换成功，上游结构可能变了"
      exit 1
    fi

    echo "   gecoosac 版本: $(grep -m1 '^PKG_VERSION' "$PKG_DIR/gecoosac/Makefile" 2>/dev/null)"
  else
    echo "::error::gecoosac 拉取失败或仓库结构变化（需要 gecoosac/ 与 luci-app-gecoosac/ 两个子目录）"
    exit 1
  fi
  rm -rf "$GECO_TMP"
fi

# ---------------------------------------------------------
# 校验：默认开启的插件必须拉到，否则 defconfig 会静默剔除
# ---------------------------------------------------------
if [ "$ADD_GECOOSAC" = "true" ]; then
  for d in gecoosac luci-app-gecoosac; do
    if [ ! -f "$PKG_DIR/$d/Makefile" ]; then
      echo "::error::$d 未拉到，config 里的 =y 会被 defconfig 剔除"
      exit 1
    fi
  done
fi

if [ "$USES_IMMORTAL_LUCI" != "true" ]; then
  if [ "$ADD_HOMEPROXY" = "true" ] && [ ! -f "$PKG_DIR/luci-app-homeproxy/Makefile" ]; then
    echo "::error::luci-app-homeproxy 未拉到"
    exit 1
  fi
  if [ "$ADD_ZEROTIER_LUCI" = "true" ] && [ ! -f "$PKG_DIR/luci-app-zerotier/Makefile" ]; then
    echo "::error::luci-app-zerotier 未拉到"
    exit 1
  fi
  if [ "$ADD_VLMCSD" = "true" ] && [ ! -f "$PKG_DIR/luci-app-vlmcsd/Makefile" ]; then
    echo "::error::luci-app-vlmcsd 未拉到"
    exit 1
  fi
fi

if [ "$ADD_PASSWALL2" = "true" ]; then
  # 只校验 feed 没有、必须由 passwall-packages 提供的那些
  # （xray-core / v2ray-geodata 已删，改由官方 feed 提供，不在此列）
  for d in openwrt-passwall2/luci-app-passwall2 \
           openwrt-passwall-packages/chinadns-ng \
           openwrt-passwall-packages/tcping \
           openwrt-passwall-packages/geoview \
           openwrt-passwall-packages/shadowsocks-rust \
           openwrt-passwall-packages/shadowsocksr-libev \
           openwrt-passwall-packages/simple-obfs \
           openwrt-passwall-packages/v2ray-plugin; do
    if [ ! -f "$PKG_DIR/$d/Makefile" ]; then
      echo "::error::$d 未拉到，luci-app-passwall2 的依赖会被 defconfig 静默剔除"
      exit 1
    fi
  done

  # 反向校验：这 5 个必须已被删除，否则会与 feed 版重复定义、把 sing-box-tiny 顶掉
  for d in sing-box smartdns microsocks xray-core v2ray-geodata; do
    if [ -d "$PKG_DIR/openwrt-passwall-packages/$d" ]; then
      echo "::error::passwall 版 $d 仍然存在，会与官方 feed 版冲突（sing-box-tiny 会消失）"
      exit 1
    fi
  done
fi

if [ "$ADD_WECHATPUSH" = "true" ] \
   && [ ! -f "$PKG_DIR/luci-app-wechatpush-tty228/Makefile" ]; then
  echo "::error::luci-app-wechatpush 未拉到（预期在 $PKG_DIR/luci-app-wechatpush-tty228）"
  exit 1
fi

if [ "$ADD_DDNS_DNSPOD" = "true" ]; then
  for f in Makefile files/update_dnspod_com.sh files/dnspod.com.json; do
    if [ ! -f "$PKG_DIR/ddns-scripts-dnspod-com-local/$f" ]; then
      echo "::error::ddns-scripts-dnspod-com-local/$f 缺失，dnspod.com 脚本编不进固件"
      exit 1
    fi
  done
fi

if [ "$ADD_VLMCSD" = "true" ]; then
  # 自带版本必须就位，且 init 里不能有 procd_add_jail（本机型内核无 SECCOMP/NAMESPACES）
  VLM_INIT="$PKG_DIR/vlmcsd-local/files/vlmcsd.init"
  if [ ! -f "$VLM_INIT" ]; then
    echo "::error::$VLM_INIT 缺失，vlmcsd 编不进固件"
    exit 1
  fi
  # 只查非注释行，注释里提到 procd_add_jail 是说明性文字，不算
  if grep -vE '^[[:space:]]*#' "$VLM_INIT" | grep -q 'procd_add_jail'; then
    echo "::error::$VLM_INIT 仍含 procd_add_jail，本机型内核无 SECCOMP/NAMESPACES，服务会起不来"
    exit 1
  fi
  echo "✅ vlmcsd init 就绪: $VLM_INIT（无 ujail）"
fi

# ---------------------------------------------------------
# autocore：LuCI 首页显示 SoC 温度（Architecture 行）
#
# 本步只做「确认 autocore 在源码里」，不修改它的 Makefile。
#
# 为什么启用 autocore 就有温度：
#   autocore 无条件安装 /sbin/cpuinfo（不像 tempinfo 有 TARGETID 条件），
#   该脚本在非 x86/bcm/ipq 平台走 `*)` 分支，读
#   /sys/class/thermal/thermal_zone0/temp。rtl9617c 目标只定义一个
#   thermal zone（rtk-taurus.dtsi 的 thermal-zones/cpu-thermal），
#   所以 thermal_zone0 必然是 cpu-thermal，能直接读到温度。
#
#   首页 10_system.js 里：
#       _('Architecture'), cpuinfo.cpuinfo || boardinfo.system
#   所以 cpuinfo 的输出（形如
#       ARMv8 Processor rev 1 x 4 (1000MHz, 47.2°C)
#   ）会连温度一起显示在 Architecture 这一行。
#
#   另外 autocore 自带 luci-mod-status-autocore.json，授予 ubus
#   getCPUInfo 权限 —— luci-mod-status-index 自带 ACL 里没有它，
#   缺了会被 rpcd 拒绝、Architecture 退回 boardinfo.system（只有 arm64）。
#   所以 /sbin/cpuinfo 与这个 ACL 都依赖 autocore 在位。
#
# ⚠ 不启用 autocore 则 /sbin/cpuinfo 不存在 → getCPUInfo 返回 {}
#   → Architecture 行没有任何温度。这就是首页原先没温度的原因。
#
# ⚠ autocore 只存在于 crysister/rtl9617c-immortalwrt 的
#   package/emortal/autocore；lyq1996/rtl9617c-openwrt 没有这个包。
#   那种情况下只告警，不中断构建。
# ---------------------------------------------------------
if [ "$ADD_AUTOCORE" = "true" ]; then
  AUTOCORE_MK=""
  for f in package/emortal/autocore/Makefile package/lean/autocore/Makefile; do
    [ -f "$f" ] && AUTOCORE_MK="$f" && break
  done

  if [ -z "$AUTOCORE_MK" ]; then
    echo "::warning::当前源码没有 autocore（lyq1996 源码不含此包）"
    echo "::warning::LuCI 首页 Architecture 行不会显示 SoC 温度"
  else
    if [ ! -f "$(dirname "$AUTOCORE_MK")/files/cpuinfo" ]; then
      echo "::error::$AUTOCORE_MK 存在但缺少 files/cpuinfo，温度将无法显示"
      exit 1
    fi
    echo "✅ autocore 就绪: $AUTOCORE_MK（cpuinfo 无条件安装，含 SoC 温度）"
  fi
fi

echo "=========================================="
echo "diy-part1.sh 完成"
echo "=========================================="
