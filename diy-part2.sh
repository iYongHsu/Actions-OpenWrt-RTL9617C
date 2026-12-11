#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part2.sh
# Description: RTL9617C OpenWrt DIY script part 2（在 .config 加载之后运行，cwd = openwrt 根目录）
#
#   1) 时区 Asia/Shanghai (CST-8)
#   2) 校验 files/www/iptv.m3u8 是否被带入（只校验，不生成）
#   3) 校验 autocore 在位（首页 Architecture 行 SoC 温度）
#   3b) 校验 wechatpush PR #419 补丁（cron 计划任务注册）
#   4) vlmcsd 去重（feed 有就用 feed 版）并去掉 feed 版 init 的 procd_add_jail
#   5) dnspod.com 去重（feed 有就用 feed 版）
#
# 本仓库原则：**除下面这几项，其余全部保持 ponwrt 上游默认**。
#   - 不改默认 LAN 地址（上游 192.168.1.1）
#   - 不改主机名（上游 OpenWrt）
#   - 不改主题（ponwrt 用 ImmortalWrt 的 luci feeds，默认已是 argon）
#   - 不加固件版本后缀（保持上游 DISTRIB_DESCRIPTION 原样）
#
# 想改其中任何一项时，在对应位置显式加回改写逻辑即可。

set -euo pipefail

echo "=========================================="
echo "默认值定制：时区 (diy-part2.sh)"
echo "=========================================="

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
#   只动时区，LAN / 主机名等保持上游。
# ---------------------------------------------------------
CFG="package/base-files/files/bin/config_generate"

if [ -f "$CFG" ]; then
  sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
  sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过默认值修改"
fi

# ---------------------------------------------------------
# 2. 校验 IPTV 列表已随 files/ 带入
#    workflow 在上一步已执行 `mv files openwrt/files`，OpenWrt 构建系统会把
#    files/ 的内容原样覆盖进 rootfs。这里只做存在性与内容校验，出问题早报错。
#    → 最终固件里的路径：/www/iptv.m3u8
#    → 访问地址：http://192.168.1.1/iptv.m3u8
# ---------------------------------------------------------
IPTV="files/www/iptv.m3u8"

if [ -f "$IPTV" ]; then
  if head -n 1 "$IPTV" | grep -q '^#EXTM3U'; then
    echo "✅ IPTV 列表已带入: /www/iptv.m3u8 ($(grep -c '^#EXTINF' "$IPTV") 个频道, $(wc -c < "$IPTV") 字节)"
  else
    echo "::error::$IPTV 首行不是 #EXTM3U，文件可能损坏"
    exit 1
  fi
else
  echo "::warning::files/www/iptv.m3u8 不存在，固件将不含 IPTV 列表"
fi

# ---------------------------------------------------------
# 2b. 校验 autocore 是否在位（LuCI 首页 Architecture 行的 SoC 温度）
#
#    首页 10_system.js 里：
#        _('Architecture'), cpuinfo.cpuinfo || boardinfo.system
#    温度是 cpuinfo 输出的一部分，形如
#        ARMv8 Processor rev 1 x 4 (1000MHz, 47.2°C)
#
#    这里不修改 autocore，只确认两件事：
#      1. /sbin/cpuinfo 的源文件在（autocore 无条件安装它，
#         不像 tempinfo 受 TARGETID 条件限制）
#      2. autocore 自带的 luci-mod-status-autocore.json 在
#         （授予 ubus getCPUInfo 权限；luci-mod-status-index 自带 ACL
#          里没有它，缺了会被 rpcd 拒绝，Architecture 退回 boardinfo.system）
#
#    不启用 autocore → 这两样都不存在 → Architecture 行没有任何温度。
# ---------------------------------------------------------
AUTOCORE_DIR=""
for d in package/emortal/autocore package/lean/autocore; do
  [ -f "$d/Makefile" ] && AUTOCORE_DIR="$d" && break
done

if [ -n "$AUTOCORE_DIR" ]; then
  if [ ! -f "$AUTOCORE_DIR/files/cpuinfo" ]; then
    echo "::error::$AUTOCORE_DIR/files/cpuinfo 缺失，Architecture 行不会有温度"
    exit 1
  fi
  echo "✅ autocore cpuinfo 就绪（Architecture 行将显示 SoC 温度）"

  if [ -f "$AUTOCORE_DIR/files/luci-mod-status-autocore.json" ]; then
    echo "✅ autocore 自带 ACL（含 getCPUInfo 授权）"
  else
    echo "::error::$AUTOCORE_DIR 缺少 luci-mod-status-autocore.json，cpuinfo 会被 ACL 拒绝"
    exit 1
  fi
else
  echo "::warning::当前源码没有 autocore（lyq1996 源码不含此包），首页 Architecture 行不会有温度"
fi

# ---------------------------------------------------------
# 2c. 校验 wechatpush PR #419 补丁是否到位
#
#     https://github.com/tty228/luci-app-wechatpush/pull/419
#
#     问题：send 在 read_config() 里调用 cron()，而 cron() 会
#     `/etc/init.d/cron stop` + `start`。新版 procd 在服务退出时清理同一
#     cgroup 的剩余进程，定时推送脚本正属于 cron 的 cgroup → stop 时被杀，
#     执行不到 start，表现为推送中断 + cron 服务停止。
#
#     diy-part1.sh 已负责应用补丁（并在上游合并后自动跳过）。
#     这里只做最终校验：脚本里 read_config() 不能再有裸 cron 调用，
#     否则定时推送会误杀 cron。
#
#     上游若已合并，补丁不会被打，但上面的条件同样成立 → 校验依然通过。
# ---------------------------------------------------------
WP_SCRIPT="package/custom/luci-app-wechatpush-tty228/root/usr/share/wechatpush/wechatpush"

if [ -f "$WP_SCRIPT" ]; then
  if sed -n '/^read_config()/,/^}/p' "$WP_SCRIPT" | grep -qE '^[[:space:]]*cron[[:space:]]*$'; then
    echo "::error::wechatpush 的 read_config() 仍在调用 cron，定时推送会误杀 cron 服务"
    echo "::error::PR #419 补丁未生效，检查 diy-part1.sh 的 ADD_WECHATPUSH 段"
    exit 1
  fi
  echo "✅ wechatpush PR #419 已生效（cron 不再从定时推送中重启）"
else
  echo "::warning::未找到 $WP_SCRIPT（未启用 wechatpush 时属正常）"
fi

# ---------------------------------------------------------
# 2d. luci-app-upnp：修复「活动端口映射列表为空」
#
#     LuCI 的 UPnP 页面（服务 → UPnP IGD & PCP/NAT-PMP）里
#     「Active Service Port Maps」始终为空，但映射实际是生效的。
#
#     数据链路：upnp.js → ubus luci.upnp.get_status →
#               /usr/share/rpcd/ucode/luci.upnp →
#               popen('nft --handle list chain inet fw4 upnp_prerouting')
#
#     luci.upnp 用正则解析 nft 文本输出，写死了
#         th dport ([0-9]+) dnat ip to
#     而 miniupnpd-nftables 2.3.11 生成的规则中间多了一段计数器：
#         ... th dport 31937 counter packets 0 bytes 0 dnat ip to 192.168.1.205:31937
#     正则对不上 → 所有规则被丢弃 → 页面显示无映射。
#     /var/run/miniupnpd.leases 与 nft 链本身都是齐的，纯显示层 bug。
#
#     补丁把中间空白放宽为 `.*`（同行内匹配、可匹配空串，旧格式仍兼容）。
#
#     ⚠ 必须在 feeds update 之后打：目标文件在 feeds/luci 里，
#       diy-part1.sh 跑在 feeds 之前，那时路径还不存在。
#       本脚本（diy-part2.sh）位于 Install feeds 之后，时机正确。
# ---------------------------------------------------------
if [ -d feeds ]; then
  UPNP_UC=""
  for f in feeds/*/applications/luci-app-upnp/root/usr/share/rpcd/ucode/luci.upnp; do
    [ -f "$f" ] && UPNP_UC="$f" && break
  done

  if [ -z "$UPNP_UC" ]; then
    echo "ℹ️ 未找到 luci-app-upnp 的 luci.upnp（未启用该包时属正常），跳过"
  else
    # 已含 "dport ([0-9]+).* dnat" 说明上游已修复
    if grep -q 'th dport (\[0-9\]+)\.\* dnat ip to' "$UPNP_UC"; then
      echo "ℹ️ $UPNP_UC 正则已是修复版（上游已修或本补丁此前已应用），跳过"
    elif ! grep -q 'th dport (\[0-9\]+) dnat ip to' "$UPNP_UC"; then
      echo "::warning::$UPNP_UC 未找到预期的旧正则，上游结构可能已变化，跳过补丁"
      grep -n 'th dport' "$UPNP_UC" | sed 's/^/  当前: /' || true
    else
      # 就地替换，不依赖 git（feeds 是独立 git 仓库，且此文件路径唯一）
      sed -i 's|th dport (\[0-9\]+) dnat ip to|th dport ([0-9]+).* dnat ip to|' "$UPNP_UC"
      if ! grep -q 'th dport (\[0-9\]+)\.\* dnat ip to' "$UPNP_UC"; then
        echo "::error::$UPNP_UC 补丁未能生效，UPnP 页面仍会显示无映射"
        exit 1
      fi
      echo "✅ luci-app-upnp 已修复（nft counter 段不再导致映射列表为空）"
      grep -n 'th dport (\[0-9\]+)\.\* dnat ip to' "$UPNP_UC" | sed 's/^/   /'
    fi
  fi
fi

# ---------------------------------------------------------
# 3. vlmcsd：避免同名包重复定义 + 去掉 feed 版 init 的 procd_add_jail
#
#    diy-part1.sh 把自带版 vlmcsd 放在 packages/custom/vlmcsd-local（目录名
#    特意与 feed 里的 vlmcsd 不同，避免被 include/scan.awk 按目录名去重掉）。
#    但如果当前源码的 packages feed 自带 net/vlmcsd，就会出现**两个源目录
#    都提供包名 vlmcsd** 的情况 —— scripts/package-metadata.pl 会把两个源
#    都写进 package-y，两边都编、都装 vlmcsd，最后谁覆盖谁不确定。
#
#    所以这里在 feeds install 之后做判定：
#      · feed 有 vlmcsd → 删掉本地 vlmcsd-local，用 feed 版（并去 jail）
#      · feed 没有      → 保留本地 vlmcsd-local（自带版，init 本来就没有 jail）
#
#    为什么要去 jail：本机型 generic 内核配置里 CONFIG_SECCOMP /
#    CONFIG_NAMESPACES 都是关闭的（target/linux/generic/config-6.18），
#    ujail 在这种内核上无法启动实例 → vlmcsd 静默不运行。
#    本步骤在 feeds install 之后执行，能看到 feeds/ 内容；幂等。
# ---------------------------------------------------------
VLM_LOCAL="package/custom/vlmcsd-local"
VLM_FEED=""
if [ -d feeds ]; then
  for d in feeds/*/net/vlmcsd feeds/*/utils/vlmcsd; do
    [ -f "$d/Makefile" ] && VLM_FEED="$d" && break
  done
fi

if [ -n "$VLM_FEED" ]; then
  echo "ℹ️ feed 自带 vlmcsd（$VLM_FEED），移除本地副本以避免同名包重复定义"
  rm -rf "$VLM_LOCAL"

  init="$VLM_FEED/files/vlmcsd.init"
  if [ -f "$init" ] && grep -vE '^[[:space:]]*#' "$init" | grep -q 'procd_add_jail'; then
    sed -i -E '/procd_add_jail(_mount)?[[:space:]]/d' "$init"
    if grep -vE '^[[:space:]]*#' "$init" | grep -q 'procd_add_jail'; then
      echo "::error::$init 的 procd_add_jail 没能删干净，vlmcsd 会起不来"
      exit 1
    fi
    echo "✅ 已移除 $init 的 procd_add_jail（本机型内核无 SECCOMP/NAMESPACES）"
  fi
elif [ -d "$VLM_LOCAL" ]; then
  echo "ℹ️ feed 无 vlmcsd，使用本地副本 $VLM_LOCAL"
  if grep -vE '^[[:space:]]*#' "$VLM_LOCAL/files/vlmcsd.init" | grep -q 'procd_add_jail'; then
    echo "::error::$VLM_LOCAL/files/vlmcsd.init 含 procd_add_jail，本机型内核不支持 ujail"
    exit 1
  fi
else
  echo "::warning::既没有 feed 版也没有本地版 vlmcsd，config 里的 =y 会被 defconfig 剔除"
fi

# ---------------------------------------------------------
# 4. dnspod.com：避免同名包重复定义
#
#    diy-part1.sh 把自带的 dnspod.com 脚本放在
#    packages/custom/ddns-scripts-dnspod-com-local，但它的 PKG_NAME 是
#    ddns-scripts-dnspod-com —— 与 immortalwrt/packages 的
#    net/ddns-scripts_dnspod **包名完全相同**（只是目录名不同）。
#
#    在 crysister/rtl9617c-immortalwrt 源码下两个源都会进扫描列表，
#    同时提供 Package/ddns-scripts-dnspod-com → 重复定义、互相覆盖。
#    所以这里在 feeds install 之后判定：feed 有就用 feed 的，删掉本地副本。
# ---------------------------------------------------------
DNS_LOCAL="package/custom/ddns-scripts-dnspod-com-local"
DNS_FEED=""
if [ -d feeds ]; then
  for d in feeds/*/net/ddns-scripts_dnspod feeds/*/net/ddns-scripts-dnspod-com; do
    [ -f "$d/Makefile" ] && DNS_FEED="$d" && break
  done
fi

if [ -n "$DNS_FEED" ]; then
  echo "ℹ️ feed 自带 dnspod.com 脚本（$DNS_FEED），移除本地副本以避免同名包重复定义"
  rm -rf "$DNS_LOCAL"
elif [ -d "$DNS_LOCAL" ]; then
  echo "ℹ️ feed 无 dnspod.com 脚本，使用本地副本 $DNS_LOCAL"
fi

echo "=========================================="
echo "diy-part2.sh 完成"
echo "=========================================="
