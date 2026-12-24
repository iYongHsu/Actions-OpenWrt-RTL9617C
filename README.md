# Actions-OpenWrt-RTL9617C

用 GitHub Actions 编译 **Realtek RTL9617C（Taurus）** 10G-PON 光猫的原生 OpenWrt 固件（Linux 6.18）。

源码、feeds 与机型定义来自上游 [`lyq1996/rtl9617c-openwrt`](https://github.com/lyq1996/rtl9617c-openwrt)（默认分支 `refactor`，已内置 [`crysister/rtl9617c-packages`](https://github.com/crysister/rtl9617c-packages) 聚合源），同时兼容切换至 [`crysister/rtl9617c-immortalwrt`](https://github.com/crysister/rtl9617c-immortalwrt)。本仓库在保留 RTL9617C 全套原生硬件卸载的基础上，内置常用插件组合与 IPTV 列表定制，并与 Airoha AN758x 仓库（[`jsntit/Actions-OpenWrt-Pon`](https://github.com/jsntit/Actions-OpenWrt-Pon)）完全解耦，独立享有 10 GB Actions 缓存与独立 Release 管理。

一共三个 workflow，各管一件事：

| Workflow | 干什么 | 什么时候用 |
|---|---|---|
| **Toolchain Builder** | 只编工具链（约 20~40 分钟），结果存进缓存 | 上游升了 GCC / 改了 `toolchain/`，或者想提前把工具链准备好 |
| **RTL9617C OpenWrt Builder** | 编固件并发布 Release（tag 前缀 `rtl9617c-`） | 平时编固件都走这个 |
| **Update Checker** | 每 6 小时自动检查 `lyq1996/rtl9617c-openwrt@refactor` 新提交并提醒（不自动触发构建） | 自动巡检或手动检查上游更新 |

工具链编一次可以一直复用，固件构建会自动跳过那一段。两者通过**工具链指纹**（`.github/scripts/toolchain-fingerprint.sh`）对上同一份缓存。

---

## 快速开始

### 平时编固件

1. 打开仓库的 **Actions** 页面，左侧选 **RTL9617C OpenWrt Builder**
2. 点 **Run workflow**，核对参数（默认分支 `main`）：
   - **source**：默认 `lyq1996/rtl9617c-openwrt`（也可选 `crysister/rtl9617c-immortalwrt` 或 `fork`）
   - **branch**：默认 `auto`，**按 `source` 自动切换**（`lyq1996` → `refactor`，`crysister` → `master`），无需手动修改；需要编指定分支时才手填覆盖
   - **soc**：`rtl9617c`
   - **profile**：下拉选机型；选 `all` = 全部 3 款机型一起编
   - **profile_custom**：一般留空；上游新增下拉里还没有的机型时才填，**填了会覆盖上面的选择**
   - **config_file**：`auto`（自动加载 `configs/rtl9617c.config`）
   - **reuse_toolchain**：`true`（默认）= 命中缓存跳过工具链；`false` = 强制重编工具链
3. 跑完后在 **Releases** 里下载 `sysupgrade.itb` / `-recovery.itb`，或在本轮 Actions 页面底部下载 Artifacts

### 想单独先把工具链编好

1. Actions 页面左侧选 **Toolchain Builder**
2. 点 **Run workflow**（在默认分支 `main` 上运行，缓存可被全仓库所有分支共享）：
   - **source / branch**：与固件构建保持一致（`branch` 保持 `auto` 即可按 `source` 自动匹配）
   - **soc**：`rtl9617c`
   - **force_rebuild**：`false`（默认）= 已有缓存则跳过；`true` = 强制重编
3. 编完缓存就存好了，之后跑 **RTL9617C OpenWrt Builder** 会自动命中

---

## 支持机型表

均采用 `<BOARD>/generic` + `PER_DEVICE_ROOTFS=y`，构建系统会按机型自动合入 `target/linux/<BOARD>/image/Makefile` 中定义的专属驱动包：

> `BOARD` 由 workflow 从上游源码动态探测：旧上游 `lyq1996/rtl9617c-openwrt` 为 `rtl9617c`；`crysister/rtl9617c-immortalwrt` 自 `d9d93162b`（2026-12-22）起改名为 `taurus`。Kconfig 符号随 `BOARD` 自动切换（`CONFIG_TARGET_<BOARD>_*`），因此两种上游都兼容。

| `profile` | 型号 | 硬件与专属包说明 |
|---|---|---|
| `youhua_pt1500_h10_2p5g` | 友华 Youhua PT1500-H10 (2.5G) | 10G PON + 2.5G 口 + **原生 ARM64 FXS 电话口**（自动并入 `kmod-rtl9617c-fxs`、`rtl9617c-fxs-tools`、`luci-app-rtl9617c-fxs` 及中文包） |
| `youhua_pt1500_h01_2p5g` | 友华 Youhua PT1500-H01 (2.5G) | 10G PON + 2.5G 口，无电话口精简版 |
| `youhua_pt1570_h10_cu_2p5g` | 友华 Youhua PT1570-H10-CU (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速**（自动并入 `wpad-mbedtls`、`kmod-rtw89-8852ce`、`kmod-rtw89-8192xbe`、`kmod-rtl9617c-wfo`） |
| `youhua_pt1570_h10_ct_2p5g`（仅 ImmortalWrt） | 友华 Youhua PT1570-H10-CT (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速** + **FXS 电话口**（`DEVICE_PACKAGES` 与 CU 版相同，另含 `RTL9617C_FXS_PACKAGES`）；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfza1_2p5g` | 天邑 Tianyi TYFZA1 (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速** + **原生 ARM64 FXS 电话口与 H.248 语音网关**（通用配置启用 `kmod-rtl9617c-fxs`、`rtl9617c-fxs-tools`、`luci-app-rtl9617c-fxs`、`rtl9617c-fxs-h248` 及中文包；与复古 56k 拨号包互斥） |
| `youhua_pt1570_r10_4ge` | 友华 Youhua PT1570-R10 (4GE) | 10G PON + 4 个千兆网口 + **Wi-Fi 6 WFO 硬件加速**，无电话口 |
| `tianyi_tyfza1_4ge`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (4GE) | 4GE 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfza1_2p5g_asic`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (2.5G ASIC) | ASIC 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfza1_4ge_asic`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (4GE ASIC) | 4GE ASIC 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfca1_2p5g`（仅 ImmortalWrt） | 天邑 Tianyi TYFCA1 (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速**，无电话口；**仅 ImmortalWrt 源码支持** |
| `all` | 以上全部机型 | 一次编译所选源码支持的全部 RTL9617C 机型 |

> 注：标注"仅 ImmortalWrt"的 5 个机型只在 `crysister/rtl9617c-immortalwrt` 的设备表里定义；用默认的 `lyq1996/rtl9617c-openwrt` 构建会在参数校验阶段直接报错并提示切换源码。`fork` 源码不做机型限制，请自行确认设备表。

---

## 内置能力与插件

### 1. RTL9617C 原生硬件栈（来自主仓与 `feeds/rtl9617c`）

- **10G-PON 原生协议栈**：`rtl9617c-pon-control`（C11 + Rust OMCI/OAM）+ `luci-app-rtl9617c-pon`（光功率 DDMI 遥测、LOID/SN 认证、CPU 调频、IPTV & 组播页）
- **双核 800 MHz PE0/PE1 协处理器卸载**：`rtl9617c-pe-offload` + `luci-app-rtl9617c-pe`（FQ-CoDel / IPSec ESP / SRv6 / IPTV 组播硬件直发 / 闲时自动关钟省电）
- **智能硬件流控与首包 DPI（v2）**：`luci-app-rtl9617c-qos-v2`（TLS/QUIC SNI 首包识别、8-VoQ 硬件队列、POL2 硬件限速与流量审计；与 v1 `luci-app-rtl9617c-qos` 互斥）
- **硬件转发与网络基础**：L2/L3 FE 流表卸载（`kmod-nf-flow`、`kmod-nft-offload`、`kmod-nf-conntrack-bridge`、`kmod-nft-tproxy`）、`kmod-wireguard`、`kmod-tcp-bbr`、`kmod-sched-cake`
- **首页增强**：启用 `autocore`，LuCI 首页 Architecture 行显示 SoC 温度（见下方说明）；`feeds/rtl9617c/apply-luci-patches.sh` 在 immortalwrt 源码上会失效，不影响温度。TRNG 硬件熵源由 `luci-app-rtl9617c-pon` 的「CPU Frequency」页面提供

#### SoC 温度显示（首页 Architecture 行）

温度由 `autocore` 包提供，显示在首页 **Architecture** 这一行里：

```
Architecture    ARMv8 Processor rev 1 x 4 (1000MHz, 47.2°C)
```

原理（`immortalwrt/luci` 的 `luci-mod-status/.../10_system.js`）：

```js
_('Architecture'),     cpuinfo.cpuinfo || boardinfo.system,
```

`cpuinfo` 来自 ubus `luci.getCPUInfo`，其实现是：

```js
if (!access('/sbin/cpuinfo')) return {};
... popen('/sbin/cpuinfo') ...
```

所以要让温度出现，需要两样东西同时到位，**都由 `autocore` 提供**：

| 文件 | 作用 | 安装条件 |
|---|---|---|
| `/sbin/cpuinfo` | 输出 `架构 x 核心数 (频率, 温度)` | **无条件**安装 |
| `luci-mod-status-autocore.json` | 授予 ubus `getCPUInfo` 权限 | 无条件 |

`cpuinfo` 脚本在非 x86 / bcm / ipq 平台走 `*)` 分支，读 `/sys/class/thermal/thermal_zone0/temp`。本机型 `rtl9617c` 目标**只定义一个 thermal zone**（`rtk-taurus.dtsi` 的 `thermal-zones/cpu-thermal`，驱动 `realtek,taurus-thermal`，`CONFIG_REALTEK_TAURUS_THERMAL=y`），所以 `thermal_zone0` 必然就是 `cpu-thermal`，能直接读到温度。

> **注意 `tempinfo` 与 `cpuinfo` 的区别**：同一个包里还有个 `tempinfo`，它才是首页独立 `Temperature` 行的数据源，但它的安装受条件限制：
>
> ```make
> ifneq ($(filter ipq% mediatek% qualcommax%, $(TARGETID)),)
> 	$(INSTALL_BIN) ./files/tempinfo $(1)/sbin/
> endif
> ```
>
> 本机型 `TARGETID=rtl9617c/generic` 不匹配，所以不会有 `tempinfo`、也不会有独立的 `Temperature` 行。**但这不影响温度显示** —— 温度已经在 `cpuinfo` 里，只是混在 Architecture 行的括号中。本仓库不需要给它打补丁。

> **原先首页完全没有温度的原因**：`autocore` 根本没被启用，`/sbin/cpuinfo` 与那份 ACL 都不存在，`cpuinfo.cpuinfo` 为空，Architecture 退回 `boardinfo.system`（只有 `arm64`）。

> **`autocore` 只在 `crysister/rtl9617c-immortalwrt` 里**（`package/emortal/autocore`）。若切到 `lyq1996/rtl9617c-openwrt`，该包不存在，`diy-part1.sh` 会打 `::warning::` 跳过（不中断构建），首页 Architecture 行也就没有温度。

> **关于 `apply-luci-patches.sh`**：它打的 `100-rtl9617c-system-status.patch` 只适用于**官方 `openwrt/luci`** 的旧版 `10_system.js`。而本仓库的 `crysister/rtl9617c-immortalwrt` 源码用的是 `immortalwrt/luci`，其 `10_system.js` 本身已内置温度显示（`callTempInfo`），结构完全不同，补丁必然 `patch does not apply`。workflow 里是 `./feeds/rtl9617c/apply-luci-patches.sh || true`，失败会被吞掉、不影响构建。温度显示不依赖它。

### 2. 附加插件组合

| 插件 | 本体 / 关键依赖 | 来源说明 |
|---|---|---|
| `luci-app-frpc` | `frpc` | 官方 OpenWrt `luci` / `packages` feed |
| `luci-app-zerotier` | `zerotier` | `zerotier` 来自官方 `packages`；官方 `luci` 缺界面，由 `diy-part1.sh` 从 `immortalwrt/luci` 稀疏拉取并修正 `luci.mk` 路径 |
| `luci-app-homeproxy` | `sing-box-tiny`、`firewall4`、`kmod-nft-tproxy`、`ucode-mod-digest` | `sing-box-tiny` 来自官方 `packages`（精简版，去掉 `libcronet`，保留 QUIC/uTLS/gVisor/Clash API）；由 `diy-part1.sh` 从 `immortalwrt/homeproxy` 拉取界面 |
| `luci-app-gecoosac` | `gecoosac`、`openssl-util`、`coreutils-timeout` | 由 `diy-part1.sh` 从 `laipeng668/luci-app-gecoosac` 展平拷贝并修正 `LICENSE` 路径 |
| `luci-app-upnp` | `miniupnpd` | 官方 OpenWrt `luci` / `packages` feed；`diy-part2.sh` 会修一处上游正则 bug（见下方说明） |
| `luci-app-passwall2` | `xray-core`、`chinadns-ng`、`tcping`、`geoview`、`shadowsocks-rust-sslocal`、`shadowsocksr-libev-ssr-{local,redir}`、`simple-obfs-client`、`v2ray-plugin`、`v2ray-geo{ip,site}`、`haproxy` | 界面来自 `Openwrt-Passwall/openwrt-passwall2`，内核来自 `xiaorouji/openwrt-passwall-packages`，均由 `diy-part1.sh` 拉取到 `package/custom`。其中 `sing-box` / `smartdns` / `microsocks` / `xray-core` / `v2ray-geodata` 五个子包**改用官方 feed 版**（见下方说明） |
| `luci-app-wechatpush` | `curl`、`jq`、`bash`、`iputils-arping`、`luci-lua-runtime` | 由 `diy-part1.sh` 从 `tty228/luci-app-wechatpush` 拉取；并应用上游 PR [#419](https://github.com/tty228/luci-app-wechatpush/pull/419) 修复（见下方说明） |
| `luci-app-ddns` | `ddns-scripts`、`ddns-scripts-services`、`ddns-scripts-dnspod`、`ddns-scripts-dnspod-v3`、`ddns-scripts-dnspod-com` | 前四个来自官方 `luci` / `packages` feed；`dnspod.com` 扩展官方缺失，随仓库自带于 `packages/ddns-scripts-dnspod-com` |
| `luci-app-vlmcsd` | `vlmcsd` | `vlmcsd` 随仓库自带于 `packages/vlmcsd`（官方 feed 无此包）；界面由 `diy-part1.sh` 从 `immortalwrt/luci` 稀疏拉取 |

> 若将 `source` 切换为 `crysister/rtl9617c-immortalwrt`（其 feeds 自带 `immortalwrt/luci`），`diy-part1.sh` 会自动检测并跳过重复克隆 `luci-app-homeproxy`、`luci-app-zerotier` 与 `luci-app-vlmcsd`，避免重名包冲突。

#### 代理方案：homeproxy 与 passwall2 并存

两套代理方案同时编入，互不干扰，可在 LuCI 里按需启用其中一套：

- **homeproxy** 走 `sing-box-tiny`；**passwall2** 走 `xray-core`。
- passwall2 的内核只选 **Xray**，**不选** `Basic_Core_SingBox` / `Basic_Core_All`。原因：`sing-box-tiny` 声明了 `CONFLICTS:=sing-box`，同时选完整版 `sing-box` 会让其中一个被 `defconfig` 静默剔除。
- passwall2 的透明代理只开 **Nftables** 那套（本机型默认 `firewall4`）；`Iptables_Transparent_Proxy` 依赖 `iptables-zz-legacy`，与已选的 `iptables-nft` 冲突，故关闭。

> **关于 `sing-box` 的坑（2026-12-08 实际踩过）**
>
> `openwrt-passwall-packages` 里也有一个 `sing-box` 目录，与官方 `packages` feed 的 `net/sing-box` **目录同名**。`include/scan.awk` 遇到同名时会把本地那份标记为 override 但仍参与扫描，而 `scripts/feeds` 又拒绝用本地版覆盖 feed 版（日志里 `Not overriding core package 'sing-box'`）。两者叠加的结果是 kconfig 里 `Package/sing-box` 取自**本地那份**——它只有完整版、没有 tiny 变体，于是 `sing-box-tiny` 符号凭空消失，`defconfig` 静默剔除它，而 `+sing-box` 依赖反而点亮了完整版。
>
> 表现为「校验关键包」同时报 `sing-box 不应启用` 与 `sing-box-tiny 没有生效`。**修复方式**：`diy-part1.sh` 克隆后直接删掉 5 个与 feed 同名的子目录（`sing-box`、`smartdns`、`microsocks`、`xray-core`、`v2ray-geodata`），全部改用官方 feed 版。其中 `xray-core` 与 `v2ray-geodata` 的 feed 版与 passwall 版版本一致、包名一致（`v2ray-geodata` 同样提供 `v2ray-geoip` / `v2ray-geosite`），不影响 passwall2 功能。

#### wechatpush：PR #419 修复（cron 计划任务）

本仓库会应用上游 PR [#419](https://github.com/tty228/luci-app-wechatpush/pull/419)（作者 Aethersailor），补丁文件为 `patches/wechatpush-pr419-cron-scheduled-send.patch`。

**问题**：`wechatpush` 的 `send` 在 `read_config()` 里调用 `cron()`，而 `cron()` 会先 `/etc/init.d/cron stop` 再 `start`。新版 procd 在服务退出时会清理同一 cgroup 中的剩余进程（[procd@2de3d0e2](https://github.com/openwrt/procd/commit/2de3d0e2fdcf)，[ImmortalWrt 56d9cd66](https://github.com/immortalwrt/immortalwrt/commit/56d9cd66a8ec)），而定时推送脚本本身属于 `cron` 服务的 cgroup —— 于是在 `stop` 时被一起杀掉，执行不到后面的 `start`。

表现：推送在发送前中断，随后 `cron` 服务停止，**其他系统计划任务也不再执行**（`crontab` 条目仍在）。本固件是 ImmortalWrt 内核 + 新版 procd，正好命中该缺陷，而定时推送又是 wechatpush 的主要用法，所以必须修。

**修改**：把 `cron()` 从 `read_config()` 移到 `main()` 的服务启动流程；定时发送与测试发送仍各自读取配置并进入发送入口。

**上游合并后自动跳过**：`diy-part1.sh` 在打补丁前会做三重判断，任一成立即跳过，所以上游合并后本补丁自动失效、不会重复应用也不会因上下文变化报错：

1. 源码里 `read_config()` 已不再含裸 `cron` 调用
2. `main()` 里已有 `silent_run cron`
3. GitHub API 报告该 PR 已 `merged`

> 网络不可用或触发 API 速率限制时，按「未合并」处理并继续尝试打补丁——补丁本身有 `git apply --check` 与打完后的一致性校验兜底。`diy-part2.sh` 还会在最后再校验一次 `read_config()` 里确实没有 `cron`，防止静默产出有缺陷的固件。

#### luci-app-upnp：修复「活动端口映射列表为空」

LuCI 的「服务 → UPnP IGD & PCP/NAT-PMP」页面里，「Active Service Port Maps」列表一直是空的（显示 *There are no active port maps.*），但**端口映射实际是生效的**——纯显示层 bug。

数据链路：

```
upnp.js  →  ubus luci.upnp.get_status
         →  /usr/share/rpcd/ucode/luci.upnp
         →  popen('nft --handle list chain inet fw4 upnp_prerouting')
```

`luci.upnp` 用正则解析 nft 的**文本输出**，写死了规则格式：

```ucode
th dport ([0-9]+) dnat ip to
```

而 `miniupnpd-nftables` 2.3.11（ImmortalWrt SNAPSHOT 上）实际生成的规则里，`th dport N` 与 `dnat ip to` 之间多了一段计数器：

```
iif "pppoe-wan" @nh,72,8 0x11 th dport 31937 counter packets 0 bytes 0 dnat ip to 192.168.1.205:31937
```

正则对不上 → 所有规则被丢弃 → 页面显示无映射。此时 `/var/run/miniupnpd.leases` 与 `nft list chain inet fw4 upnp_prerouting` 都是齐全的，UPnP 本身工作正常。

**修法**：把中间空白放宽为 `.*`（同行内匹配、可匹配空串，无 counter 的旧格式照样命中，向后兼容）：

```ucode
- th dport ([0-9]+) dnat ip to
+ th dport ([0-9]+).* dnat ip to
```

`diy-part2.sh` 在 **feeds update 之后**就地 `sed` 这行（目标文件在 `feeds/luci` 里，`diy-part1.sh` 跑在 feeds 之前时路径还不存在）。幂等：正则已是修复版就跳过；上游若改了这段结构，会打 `::warning::` 并跳过而不是改坏文件。

> 该 bug 在 `openwrt/luci` 与 `immortalwrt/luci` 的 master 上均未修复。`iif ".+"` 匹配任意接口名（不限 wan）是**原有**行为，本补丁未改动。

#### DDNS：dnspod 三套脚本

`ddns-scripts` 装上后，DDNS 服务的 provider 下拉里会同时出现三个 dnspod 选项：

| provider | 对应包 | API 与认证方式 |
|---|---|---|
| `dnspod.cn` | `ddns-scripts-dnspod`（官方 feed） | 国内站 `dnsapi.cn` v2，`login_token`（ID,Token） |
| `dnspod.cn-v3` | `ddns-scripts-dnspod-v3`（官方 feed） | 腾讯云 API v3，`SecretId`/`SecretKey` + HMAC-SHA256 签名（需 `openssl-util`） |
| `dnspod.com` | `ddns-scripts-dnspod-com`（本仓库自带） | 国际站 `api.dnspod.com`，`login_token` |

> 三个 provider 的服务定义（`.json`）分别由 `ddns-scripts-services` 与 `ddns-scripts-dnspod-com` 提供，两个包都必须装，否则下拉里选不到。

#### KMS：vlmcsd

- `vlmcsd` 随仓库自带于 `packages/vlmcsd`（上游 `Wind4/vlmcsd` svn1113），默认 `enabled=0`，装好但不自启。
- 在 LuCI「服务 → Kms 服务器」里打开开关即可，客户端（Windows / Office）会自动通过 DNS `_vlmcs._tcp` SRV 记录发现它。
- **实现细节**：本机型内核关闭了 `CONFIG_SECCOMP` / `CONFIG_NAMESPACES`（见 `target/linux/generic/config-6.18`），`procd_add_jail` 在这种内核上无法启动实例。因此自带版 init 使用普通 procd 实例；若切到自带 `net/vlmcsd` 的 immortalwrt 源码，`diy-part2.sh` 会自动去掉 feed 版 init 里的 `procd_add_jail`。

### 3. IPTV 与组播说明

- **已自带**：内核 `rtl9617c-fe` 硬件组播转发、PE 协处理器 IPTV 组播直发、`luci-app-rtl9617c-pon` 内置「IPTV & 组播」页面（查看 OLT 组播通道、开关网桥 IGMP snooping / querier），以及随 `files/` 打入固件的 `/www/iptv.m3u8`（访问 `http://192.168.1.1/iptv.m3u8`）。
- **未默认预装**：不包含 `udpxy` / `luci-app-udpxy`（UDP 转 HTTP 单播）和 `igmpproxy`（三层路由组播代理）；如有需要可在 `configs/rtl9617c.config` 中追加对应包（官方 OpenWrt feeds 均有提供）。

---

## 目录说明

| 路径 | 作用 |
|---|---|
| `.github/workflows/openwrt-builder.yml` | **固件构建**（拉源码 → `diy-part1.sh` → feeds 与 submodule → 配置 → 校验关键包 → 工具链/下载缓存 → 编译 → 发布 Release） |
| `.github/workflows/toolchain-builder.yml` | **工具链构建**（只编 `tools/` + 工具链并存缓存） |
| `.github/workflows/update-checker.yml` | 上游提交定时巡检（每 6 小时检查，只发 Summary 提醒，不自动触发构建） |
| `.github/actions/build-env/action.yml` | 宿主机编译环境准备（apt 依赖 + `clang`/`lld`/`llvm` + Rust `aarch64-unknown-linux-musl` + 时区 + `/workdir`） |
| `.github/scripts/toolchain-fingerprint.sh` | **工具链指纹算法**，两个构建 workflow 共用 |
| `.github/required-packages.txt` | `defconfig` 后的必选包与禁装包（`!` 前缀）硬校验清单 |
| `configs/rtl9617c.config` | RTL9617C 基准配置（公共套件 + 中文 LuCI + 附加插件组合） |
| `configs/release.config` | 额外网络增强包（BBR / CAKE / flow offload / WireGuard / tproxy / UPnP 等），自动叠加 |
| `diy-part1.sh` | feeds update 前拉取 `homeproxy` / `luci-app-zerotier` / `gecoosac` / `passwall2` / `wechatpush` / `luci-app-vlmcsd` 到 `package/custom`，并拷入仓库自带的 `vlmcsd` 与 `ddns-scripts-dnspod-com` |
| `diy-part2.sh` | 配置加载后设置默认时区 `Asia/Shanghai`、校验 `files/www/iptv.m3u8`、autocore 温度与 wechatpush PR #419 补丁、修复 `luci-app-upnp` 映射列表正则，并对 `vlmcsd`/`dnspod.com` 做去重与去 `procd_add_jail` |
| `patches/wechatpush-pr419-cron-scheduled-send.patch` | 上游 PR #419：把 cron 计划任务注册从 `read_config()` 移到服务启动，避免定时推送误杀 cron（上游合并后自动跳过） |
| `patches/luci-app-upnp-nft-counter.patch` | 修复 `luci.upnp` 解析 nft 规则时不容忍 `counter` 段、导致 UPnP 页面映射列表为空的 bug（说明文档形式，实际由 `diy-part2.sh` 就地 sed 应用） |
| `packages/vlmcsd/` | 仓库自带的 `vlmcsd` 包（KMS 激活服务），init 已按本机型内核去掉 ujail |
| `packages/ddns-scripts-dnspod-com/` | 仓库自带的 dnspod.com DDNS 更新脚本（官方 feed 缺） |
| `files/www/iptv.m3u8` | 自定义 IPTV 直播列表，打包至固件 `/www/iptv.m3u8` |
| `.config` | 与 `configs/rtl9617c.config` 同步的兜底配置 |

---

## 客制化与编译依赖注意点

### 1. 默认值策略（`diy-part2.sh`）

| 项目 | 行为 |
|---|---|
| 时区 | 修改为 **Asia/Shanghai (`CST-8`)** |
| IPTV 列表 | 校验并带入 `/www/iptv.m3u8` |
| 默认 LAN / 主机名 / 版本号 | 保持上游默认（`192.168.1.1` / `OpenWrt`） |
| CPU 默认频率 | 遵循上游首启脚本默认锁定 **1000 MHz**（稳定性优先，可在 LuCI 中按需调整 OPP 档位） |

### 2. RTL9617C 专属宿主机工具链依赖（已在 `build-env` 自动配置）

- **Rust `cargo` + `aarch64-unknown-linux-musl`**：`rtl9617c-pon-control` 编译原生 Rust OMCI 库所需。
- **`clang` + `lld` + `llvm`**：`rtl9617c-wfo-firmware` 每次构建从源码实时编译 Taroko MIPS32 无线卸载固件 `pe-radio.bin` 所需。

### 3. 缓存机制

- **工具链缓存（`toolchain-v3-<fingerprint>`）**：缓存 `staging_dir/host`、`staging_dir/toolchain-*`、`build_dir/toolchain-*`、`build_dir/host` 四块目录，并在恢复后将戳记统一推进到未来 6 小时，确保命中后真正跳过 tools 与工具链编译（省 20~40 分钟）。
- **下载缓存（`dl-<hash>`）**：只对 `.config` 中非注释生效行做 `LC_ALL=C sort | md5sum` 计算 key，避免 feeds 包增删导致缓存频繁失效；清理残缺文件限定在 `dl/` 顶层，避免误删 `dl/go-mod-cache/`。

---

## 关联仓库

- [jsntit/Actions-OpenWrt-Pon](https://github.com/jsntit/Actions-OpenWrt-Pon) —— Airoha AN7581 / AN7583（`pbs05/ponwrt`）独立编译仓库

## 致谢

- [lyq1996/rtl9617c-openwrt](https://github.com/lyq1996/rtl9617c-openwrt) —— RTL9617C 原生 Linux 6.18 OpenWrt 主树
- [crysister/rtl9617c-packages](https://github.com/crysister/rtl9617c-packages) —— RTL9617C 全栈硬件卸载、PON/PE/QoS-v2/FXS（含 H.248 语音网关）/WFO/FTTR 软件包源
- [LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr/tree/main) —— TYFZA1 Rust FTTR 后端 + Cane 2.5G FPGA 驱动（`main`，TYFZA1 优化已合入）
- [crysister/luci-app-rtl9617c-fttr](https://github.com/crysister/luci-app-rtl9617c-fttr/tree/package) —— 配套 FTTR LuCI 控制中心
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) —— GitHub Actions workflow 模板
- [immortalwrt/homeproxy](https://github.com/immortalwrt/homeproxy) / [laipeng668/luci-app-gecoosac](https://github.com/laipeng668/luci-app-gecoosac) —— 附加插件
- [dhxdltx/IPK-installer](https://github.com/dhxdltx/IPK-installer) —— 设备端 IPK/APK 安装器（含 LuCI 页面，支持 apk 系统上 IPK→APK 转换安装）

## License

[MIT](./LICENSE)
