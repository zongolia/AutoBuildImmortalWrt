# 定制版更新日志（x86-64 ISO 流水线）

基于 wukongdaily/AutoBuildImmortalWrt 定制。固件 = ImmortalWrt 25.12.x（浮动 tag，自动跟随最新点版本），发布于 **Firmware-x86-64-OTG** Release（ISO 安装器 + img.gz 直写镜像双格式）。装机后命令行输入 `ddd` 安装到磁盘，输入 `lansetup` 设置 LAN 地址（仿 iStoreOS quickstart）。

## 2026-12-09（本次提交）
- **默认主题改为 MaoFan**：99-zongolia-theme 显式写 `luci.main.mediaurlbase=/luci-static/maofan`（实测才是默认主题真正路径，之前写 `luci.themes.mediaurlbase` 从未生效、机器一直是 aurora）；argon 保留可切换
- **预装 MaoFan 主题 v1.2.0（长期要求）**：官方 release 只有 .ipk（opkg 格式），25.12 apk 固件的官方 install.sh 也是直接解包 `data.tar.gz` 到根；改用 ImageBuilder FILES 机制做同样的解包（maofan-data + luci-app-maofan + luci-theme-maofan 三件套 + maofan-stun amd64 二进制），uci-defaults 只注册主题不切默认，本脚本 99-zongolia-theme 再把默认显式设为 MaoFan

## 2026-12-06（本次提交）
- **固件集成 BBR 拥塞控制（长期要求）**：PACKAGES 新增 `kmod-tcp-bbr`；新增 uci-defaults 99-zongolia-bbr 写 /etc/sysctl.d/90-bbr.conf（default_qdisc=fq、tcp_congestion_control=bbr，cubic 保留在内核默认可用）。以后每版固件都必须带。

## 2026-12-05（7a3b656）
- 预装 WireGuard：wireguard-tools + luci-proto-wireguard + rpcd-mod-wireguard，装好即可在 LuCI 网络→接口里添加 WireGuard

## 2026-12-04（1412150）
- **honk 默认不启用**：旁路由（DDNS/STUN/lucky）场景 dae 会劫持 UDP 导致 STUN 拿不到真实公网 IP。构建时可在 workflow 勾选 `enable_honk`（代理网关选 yes）
- workflow 新增 enable_honk 输入开关

## 2026-12-04（ab998c6）
- 预装 lucky v3.5.0（单二进制 + procd init，配置目录 /etc/lucky，面板 16601）
- 预装 vlmcsd（KMS 激活）

## 2026-12-04（387b685 + f9df7f1）
- ISO 流水线新增 **img.gz 双发布**：Firmware-x86-64-OTG Release 同时提供 ISO 安装器和 img.gz（可直接 dd 写盘 / PVE 导入），artifact 下载后复制到固定路径，不再依赖上游脚本落盘位置

## 2026-12-03（9d3d29f + 28d1fb1 + ff9ff14）
- 新增 `lansetup` 交互式 LAN 设置命令（仿 iStoreOS quickstart，解决装机后 DHCP 随机 IP 登不上 LuCI 的坑）
- 装机初始化套件（uci-defaults）：honk 面板机制修复（initialized/secret/system.dae 0600/include）、zashboard 预装（/ui/，后端选 Clash 9090）、geodata 预置到 /usr/share/v2ray/、docker data-root 指 /mnt/docker（真实 fs）、argon 主题
- 集成 luci-app-run（wukongdaily run 安装器）

## 2026-12-03（1deaec2 起）
- 25.12.x 定制构建：集成 mosdns / AdGuard Home / openclash / upnp / appfilter / quickfile / partexp / argon+kucat+三主题 / honk / python3
- 默认镜像 4G，浮动 25.12 tag

## 已知坑（迁移必读）
- 跨版本（23.05→25.12、opkg→apk）不能整盘 overlay 互拷，只走 `sysupgrade -b` + 重装包 + 单独备份 /etc/lucky
- 在线升级（owut）含自定义包（honk 等）永远校验失败属正常，升级路线 = 本流水线出新版重装 + 配置迁移
- 旧系统迁移前务必验证旧盘 rootfs_data 是否真实落盘（23.05 squashfs 若格式化失败会静默退化 RAM overlay，关机数据全丢）：读 p2 squashfs 之后字节，全零 = 数据只在内存里，趁系统活着抢救
- honk 新版机制：uci 必须 honk.main + initialized='1'；/etc/honk/system.dae 必须 0600；config.dae 末尾必须有 include { system.dae }，否则 9527/9090 不监听
