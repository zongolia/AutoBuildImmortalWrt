# 主路由版构建路线（fwxd + 自建特征库）

## 已核实的事实（2026-12-12）

- 仓库：`fanchmwrt/fanchmwrt`，分支 `fanchmwrt-25.12.6`（GPL-2.0；README 注明「家长控制」部分仅限个人使用，不得用于商业产品）。
- 应用识别核心：`package/fcm/fwxd`（用户态 daemon）+ `package/fcm/fwx`（netfilter 内核模块，`modprobe fwx`）+ `package/fcm/libfwx_common`。
- `fwxd` 依赖：`libubox libubus libuci libpthread libjson-c libblobmsg-json libuci-lua libfwx_common libsqlite3 libmosquitto libcurl libopenssl rpcd rpcd-mod-iwinfo lm-sensors`。
  - 25.12 官方 feed 里 `libmosquitto` 已拆成 `libmosquitto-nossl` / `libmosquitto-ssl`；编译前需按实际 feed 修正 Makefile 依赖。
- `fwxd` 的 UI 不是独立 LuCI 包：`luci-app-fwx.json` 只是 rpcd ACL，`fwx_root` / `fwx_data` 目录由在线应用中心填充；离线自建规则走 `/etc/fwxd/custom_feature.cfg`，由 `fwxd` 自身解析。
- 内置 `feature.cfg` 只有国外应用（Facebook/YouTube/Netflix/Amazon 等），**无微信/抖音/B站/游戏**；在线库走 `api.openappfilter.com` + `feature_token`（收费部分）。自建规则可完全绕开。
- 自定义规则格式（`fwx_custom_feature.c`）：`id~名称:[协议;源端口;目的端口;域名;URI;载荷,第二组特征...]`，例如 `3010~抖音:[tcp;;;douyin.com;;]`。
- **内核版本是硬约束**：`fwx.init` 会 `modprobe fwx`；`fwx_app_init.sh` 还会检查 kernel/固件版本码。官方 25.12.0 SDK 内核 `6.12.87~bd81971a...`，现网自制镜像内核 `6.12.118~566f115f...`，交叉编译出的 `kmod-fwx` 在现网镜像上 vermagic 必然不匹配。

## 决策

1. **不再走「SDK 编 ipk 注入现有 ImageBuilder」**——内核模块无法跨内核加载。
2. 主路由版：**直接从 `fanchmwrt/fanchmwrt@fanchmwrt-25.12.6` 源码整机构建**，配置以本仓库 `x86-64/imm25.config` 为基线，追加 `kmod-fwx` / `fwxd` / `libfwx_common` 和主路由专用包；这样内核模块与 daemon 同源码树，天然匹配。
3. 旁路由版：保持 `build-x86-64-25.12.x.yml` + `build25.sh` 不变，继续精简。
4. 产物 Release tag 分离：主路由 `Firmware-x86-64-Main`，旁路由维持现有 `Autobuild-x86-64` / `Custom-Installer-x86_64-ISO`。
5. 应用识别规则自给：把公开域名清单转换为 `custom_feature.cfg` 写入镜像 `files/etc/fwxd/custom_feature.cfg`，不使用付费 token。
6. IPv6 白名单为自研 LuCI 插件（见 `../ipv6-whitelist/README.md`），只随主路由镜像发布。

## 仍待验证

- 用 `fanchmwrt-25.12.6` 源码 make defconfig 后，`imm25.config` 中哪些符号被丢弃，需在首次 workflow 日志里比对。
- `libmosquitto` 依赖名修正补丁是否需要在 Makefile 里 `sed`，取决于 fanchmwrt 分支自带 feed 版本。
- 主路由镜像暂不承诺与旁路由镜像逐包一致（MaoFan/主题等在源码版需要重做一遍 FILES 注入）；首版以功能可用为验收目标。
