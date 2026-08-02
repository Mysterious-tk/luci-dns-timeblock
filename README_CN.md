[English](README.md) | **简体中文**

# luci-dns-timeblock

在 OpenWrt 和 iStoreOS 上按计划全局屏蔽 DNS 域名。本 LuCI 应用通过 dnsmasq，让选定域名在指定星期和时段内返回 NXDOMAIN。

> English summary: Schedule global DNS domain blocking by weekday and time on OpenWrt/iStoreOS.

## 功能

- 现代 LuCI JavaScript 界面，菜单位于 **服务 → DNS 定时屏蔽**。
- 支持多条规则，可选择星期、指定时段或全天模式。
- 支持跨午夜；午夜后的部分归属于所选的开始日。
- 严格校验并规范化域名，接受 `*.example.com` 输入。
- 通过 dnsmasq NXDOMAIN 规则同时屏蔽根域名和子域名。
- 支持所有已启用的 dnsmasq 实例，不修改 `/etc/config/dhcp`。
- 每条规则提供临时的 **立即屏蔽**、**立即放行** 和 **恢复自动** 控制。
- 原子更新配置，并具备语法检查、并发锁、变化检测和 dnsmasq restart 失败回滚。
- 显示运行状态和有限事件记录，不开启 DNS 查询日志。

## 兼容性

| 系统 | 版本 |
| --- | --- |
| iStoreOS | 24.10 |
| OpenWrt | 23.05、24.10 |

软件包架构为 `all`。Release 构建使用 OpenWrt 23.05.5 与 24.10.6 x86_64 SDK 验证。

## 安装

从最新的 [GitHub Release](https://github.com/toktc/luci-dns-timeblock/releases) 下载两个 IPK 文件，复制到路由器，然后执行：

```sh
opkg update
opkg install /tmp/luci-app-dns-timeblock_*.ipk
opkg install /tmp/luci-i18n-dns-timeblock-zh-cn_*.ipk  # 可选中文界面
```

刷新 LuCI 后进入 **服务 → DNS 定时屏蔽**。如果菜单仍有缓存，请重新登录，或执行 `/etc/init.d/rpcd restart`。

升级并保留 UCI 配置：

```sh
opkg install /tmp/luci-app-dns-timeblock_*.ipk
opkg install /tmp/luci-i18n-dns-timeblock-zh-cn_*.ipk
```

卸载：

```sh
opkg remove luci-i18n-dns-timeblock-zh-cn
opkg remove luci-app-dns-timeblock
```

卸载时会停止服务、移除带标记的 cron 段，并清除托管的 dnsmasq 配置。opkg 可能把配置文件 `/etc/config/dns-timeblock` 保留为备份。

## 配置

每条规则包含一个时段；多个时段请创建多条规则。开始时间包含，结束时间不包含。定时规则的开始和结束时间不能相同，全天屏蔽请使用全天模式。

`/etc/config/dns-timeblock` 示例：

```uci
config global 'global'
	option enabled '1'

config rule 'school_nights'
	option name '上学日夜间'
	option enabled '1'
	option schedule_type 'timed'
	list weekdays '1'
	list weekdays '2'
	list weekdays '3'
	list weekdays '4'
	list weekdays '5'
	option start_time '20:00'
	option end_time '08:00'
	list domain 'example.com'
	list domain '*.games.example'
```

域名会转成小写，并移除开头的 `*.` 和末尾点。重复域名，以及已经被生效父域名覆盖的子域名会被省略。URL、IP 地址、端口、空值及可注入 dnsmasq 配置的字符会被拒绝。

## 手动控制

- 定时规则的覆盖会持续到计划状态下一次变化。
- 全天规则的覆盖会持续到下一个本地午夜。
- **恢复自动** 会立即删除覆盖。
- 覆盖信息只保存在 `/tmp`；路由器重启后恢复自动计划。

## 命令与 RPC 接口

```text
dns-timeblock apply
dns-timeblock status --json
dns-timeblock override <section> block|allow|auto
dns-timeblock clear
```

ubus 对象 `luci.dns-timeblock` 提供只读的 `status`、`events(limit)`，以及受 ACL 保护的 `apply`、`set_override(section, mode)` 方法。

## 构建

把本仓库放到 OpenWrt SDK 的 `package/luci-dns-timeblock`，更新并安装 `luci` 与 `packages` feeds，然后执行：

```sh
make defconfig
make package/luci-dns-timeblock/compile V=s
```

CI 会在两个受支持的 SDK 版本上构建。推送 `v*` 标签后，会发布主包、简体中文语言包和 `SHA256SUMS`。

## 限制

- 规则作用于所有使用路由器 dnsmasq 的客户端，不支持按客户端设置策略。
- 不拦截外部 DNS、DoH、Android 私人 DNS、VPN、硬编码 IP，也不阻断已经建立的连接。
- 只能按域名屏蔽，不能按 URL 路径屏蔽网页。
- 路由器必须具有正确的时间和时区。
- v1 每条规则只支持一个时段。
- GitHub Release IPK 可手动安装到 iStoreOS，但不会自动进入 iStore 官方商店列表。

## 安全与隐私

本应用不会启用 dnsmasq 查询日志，只记录规则状态变化、手动操作、dnsmasq reload/restart 和错误。RPC 只暴露固定命令集合，校验用户可控参数，并对每个参数做 POSIX 安全引用。之所以使用安全引用，是因为受支持 OpenWrt 版本自带的 ucode，其 `fs.popen()` 只接受命令字符串，尚不支持 argv 数组。

## 许可证

Copyright 2026 **toktc tk**。使用 [Apache License 2.0](LICENSE) 授权，另见 [NOTICE](NOTICE)。

项目主页：<https://github.com/toktc/luci-dns-timeblock>
