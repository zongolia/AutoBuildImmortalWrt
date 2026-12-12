# IPv6 终端白名单（自研 LuCI 插件）

## 交互

LuCI：`网络 → IPv6 终端白名单`

- 列表来自 `/tmp/dhcp.leases`（主机名 + IPv4 + MAC），勾选某个 IPv4 终端即选中该终端 MAC
- 保存后写入 `/etc/config/v6whitelist` 的 `allowed_mac` 列表，并立即重生成 nft 规则
- 支持随时取消勾选；空白名单自动 fail-open（不启用过滤），不会把新装机器锁死

## 实现

- CLI：`/usr/bin/v6whitelist`
  - `--leases-json`：租约 JSON
  - `--add/--remove/--list/--apply/--status`
- nft 规则：`/etc/nftables.v6whitelist.nft`，独立 `table bridge v6whitelist`
  - `iifname br-lan ether saddr != @allowed_macs meta nfproto ipv6 drop`（上行）
  - `oifname br-lan ether daddr != @allowed_macs meta nfproto ipv6 drop`（下行/RA）
  - 只过滤 IPv6，IPv4 / ARP 不受影响；判定只看 MAC，前缀变化和临时 v6 地址均不影响
- 开机：`/etc/init.d/v6whitelist`；DHCP 事件：`/etc/hotplug.d/dhcp/90-v6whitelist`
- LuCI：`/usr/lib/lua/luci/controller/v6whitelist.lua` + `view/v6whitelist.htm`
- rpcd ACL：`/usr/share/rpcd/acl.d/luci-app-v6whitelist.json`

## 限制（必读）

- Android/iOS 的「随机/私有 MAC」会让按 MAC 的判定失效；界面需在后续版本加提示
- 白名单终端如需固定入站端口，仍建议用固定 IPv6 后缀（EUI-64 / DHCPv6 hostid）写 fw4 规则，不要开放全端口
- 本插件只随主路由镜像发布；旁路由镜像不得包含

## 本地校验（已执行）

- `sh -n` 通过：CLI / init / hotplug / uci-defaults
- 用 stub `uci`/`nft` 跑通：`--leases-json` 输出正确；`--add`/`--remove` 正确维护列表；`--apply` 生成规则且 fail-open 分支正确
- 未在真实 nftables 内核上跑过；首版上机前须用 `nft -c -f` 实机校验
