# LuCI 插件汉化固化方案（zongolia/AutoBuildImmortalWrt）

## 背景
2026-12 实测 205 旁路由（ImmortalWrt 25.12，我们编译的镜像）：
18 个 luci-app 中，16 个自带 `luci-i18n-*-zh-cn` 中文包，`luci-app-run` 自带
`i18n.json`（含完整 zh 段且默认中文）。**唯一缺中文的是 `luci-app-adguardhome`
的 LuCI 配置页**——因为 25.12 的 openwrt/luci 上游从未提供
`luci-i18n-adguardhome-zh-cn` 这个包，所以 `luci-app-adguardhome` 装上来就是英文。

注意区分两层：
- **LuCI 配置页**（服务→AdGuard Home）：只有约 30 个服务级配置词（用户/组/目录/日志），
  这是缺中文的部分，本方案汉化它。
- **AdGuard Home 本体 Web UI**（过滤器/日志/统计）：Go 二进制 v1.0.1 内置简体中文，
  在 AGH 后台「设置→常规→语言」切「简体中文」即可，与 LuCI 汉化无关。

## 固化方式（已落地）
镜像用 ImageBuilder 的 `FILES_DIR` 覆盖机制：workflow 把仓库 `files/` 挂载到
`/home/build/immortalwrt/files`，`make image ... FILES=...` 会把该目录内容覆盖进固件。
因此我们直接放入汉化后的源码文件，每次编译自动带上，不依赖上游是否发布中文包：

```
files/www/luci-static/resources/view/adguardhome/config.js   # 43 处英文→中文
```

该文件来自上游 `luci-app-adguardhome` 的 `config.js`，用 `_('...')` 包裹的文案逐条替换为
中文（保留 `_()` 结构：LuCI 找不到译文时回退原文，此处原文已是中文，安全）。
源文件备份见工作区 `config.js.orig`，汉化版 `config.js.zh`。

## 以后编译必须"无残缺插件"的检查清单（每次出镜像后核对）
1. **语言包齐全**：`x86-64/build25.sh` 已为每个 luci-app 配了 `luci-i18n-*-zh-cn`
   （firewall/diskman/package-manager/ttyd/filemanager/argon-config/appfilter/upnp/
   mosdns/nlbwmon/sqm/statistics/netspeedtest/base）。新增 app 时必须同步加对应 zh-cn 包，
   除非该 app 无中文包（如 adguardhome）→ 则走 FILES_DIR 源码汉化。
2. **无 zh-cn 包的 app**：必须确认其页面是自带中文（如 run 的 i18n.json）或用
   FILES_DIR 覆盖汉化，二者必居其一，否则就是"残缺插件"，禁止出镜像。
3. **验证命令**（在刷好的机器上）：
   `apk info | grep luci-app` 列出所有 app，逐个确认菜单/页面有中文；
   重点看 `grep -oE "_\\('[^']*'\\)" /www/luci-static/resources/view/<app>/*.js | grep -E '[A-Za-z]{3}'`
   是否还有未翻译的英文文案。

## 已知无需处理
- `luci-app-run`：自带 `www/luci-static/resources/view/run/i18n.json`，zh 段 34 条全中文，
  `getLang()` 默认返回 `zh`，已是完整中文。
- 菜单标题 "AdGuard Home"：品牌名，官方中文同样保留英文，非残缺。

## 日期
2026-12-15 首次落地。
