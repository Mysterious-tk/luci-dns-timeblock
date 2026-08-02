**English** | [简体中文](README_CN.md)

# luci-dns-timeblock

Schedule global DNS domain blocking on OpenWrt and iStoreOS. This LuCI application uses dnsmasq to return NXDOMAIN for selected domains during configured weekdays and time ranges.

> 中文摘要：这是一个适用于 OpenWrt/iStoreOS 的 DNS 定时屏蔽插件，可按星期与时间段全局屏蔽指定域名。

## Features

- Modern LuCI JavaScript interface under **Services → DNS Time Block**.
- Multiple rules with weekday, timed or all-day schedules.
- Overnight ranges; the part after midnight belongs to the selected start day.
- Strict domain validation and normalization, including `*.example.com` input.
- Root-domain and subdomain blocking through dnsmasq NXDOMAIN rules.
- Support for every enabled dnsmasq instance without modifying `/etc/config/dhcp`.
- Temporary per-rule **Block now**, **Allow now**, and **Automatic** controls.
- Atomic configuration updates, syntax checks, locking, change detection, and dnsmasq restart rollback.
- Runtime status and limited event logging without DNS query logging.

## Compatibility

| System | Version |
| --- | --- |
| iStoreOS | 24.10 |
| OpenWrt | 23.05, 24.10 |

The packages are architecture-independent (`all`). Release builds are verified with the OpenWrt 23.05.5 and 24.10.6 x86_64 SDKs.

## Installation

Download both IPK files from the latest [GitHub Release](https://github.com/toktc/luci-dns-timeblock/releases), copy them to the router, then run:

```sh
opkg update
opkg install /tmp/luci-app-dns-timeblock_*.ipk
opkg install /tmp/luci-i18n-dns-timeblock-zh-cn_*.ipk  # optional Chinese UI
```

Refresh LuCI and open **Services → DNS Time Block**. If the menu is cached, log in again or run `/etc/init.d/rpcd restart`.

To upgrade while preserving UCI settings:

```sh
opkg install /tmp/luci-app-dns-timeblock_*.ipk
opkg install /tmp/luci-i18n-dns-timeblock-zh-cn_*.ipk
```

To uninstall:

```sh
opkg remove luci-i18n-dns-timeblock-zh-cn
opkg remove luci-app-dns-timeblock
```

Uninstalling stops the service, removes its marked cron block, and clears the managed dnsmasq configuration. The conffile `/etc/config/dns-timeblock` may be retained by opkg as a backup.

## Configuration

Each rule has one time range. Create multiple rules for multiple ranges. Start is inclusive and end is exclusive. A timed rule may not use the same start and end time; use all-day mode instead.

Example `/etc/config/dns-timeblock`:

```uci
config global 'global'
	option enabled '1'

config rule 'school_nights'
	option name 'School nights'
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

Domains are converted to lowercase and stripped of a leading `*.` and trailing dots. Duplicate domains and child domains already covered by an active parent are omitted. URLs, IP addresses, ports, empty values, and dnsmasq configuration characters are rejected.

## Manual controls

- A timed-rule override lasts until its scheduled state next changes.
- An all-day-rule override lasts until the next local midnight.
- **Automatic** removes the override immediately.
- Overrides live only in `/tmp`; a router reboot restores automatic scheduling.

## Command and RPC interfaces

```text
dns-timeblock apply
dns-timeblock status --json
dns-timeblock override <section> block|allow|auto
dns-timeblock clear
```

The ubus object `luci.dns-timeblock` exposes read-only `status` and `events(limit)` methods plus ACL-protected `apply` and `set_override(section, mode)` methods.

## Building

Place this repository in an OpenWrt SDK under `package/luci-dns-timeblock`, update/install the `luci` and `packages` feeds, then run:

```sh
make defconfig
make package/luci-dns-timeblock/compile V=s
```

CI builds against both supported SDK lines. A `v*` tag publishes the main package, Simplified Chinese translation package, and `SHA256SUMS`.

## Limitations

- Rules affect all clients using the router's dnsmasq; client-specific policies are not supported.
- This does not intercept external DNS, DoH, Android Private DNS, VPN traffic, hard-coded IP addresses, or established connections.
- Blocking applies to domains only, not URL paths.
- Correct router time and timezone are required.
- Version 1 supports one time range per rule.
- GitHub Release IPKs can be installed manually on iStoreOS but are not listed automatically in the official iStore catalog.

## Security and privacy

The application does not enable dnsmasq query logging. It records only rule state changes, manual actions, dnsmasq reload/restart actions, and errors. RPC methods expose only a fixed command set, validate user-controlled parameters, and POSIX-quote every argument. This quoting is required because the ucode versions shipped by supported OpenWrt releases accept only a command string in `fs.popen()`; they do not yet support an argv array.

## License

Copyright 2026 **toktc tk**. Licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE).

Project: <https://github.com/toktc/luci-dns-timeblock>
