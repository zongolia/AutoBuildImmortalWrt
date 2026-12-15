#!/bin/bash
# Log file for debugging
# 目前支持少部分第三方软件apk 通过打开shell/apk-custom-packages.sh的注释来集成
source shell/apk-custom-packages.sh
echo "第三方apk软件包: $CUSTOM_PACKAGES"
LOGFILE="/tmp/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >> $LOGFILE
echo "编译固件大小为: $PROFILE MB"
echo "Include Docker: $INCLUDE_DOCKER"

echo "Create pppoe-settings"
mkdir -p  /home/build/immortalwrt/files/etc/config

# 创建pppoe配置文件 yml传入环境变量ENABLE_PPPOE等 写入配置文件 供99-custom.sh读取
cat << EOF > /home/build/immortalwrt/files/etc/config/pppoe-settings
enable_pppoe=${ENABLE_PPPOE}
pppoe_account=${PPPOE_ACCOUNT}
pppoe_password=${PPPOE_PASSWORD}
EOF

echo "cat pppoe-settings"
cat /home/build/immortalwrt/files/etc/config/pppoe-settings

if [ -z "$CUSTOM_PACKAGES" ]; then
  echo "⚪️ 未选择 任何第三方软件包"
else
  # ============= 同步第三方插件库==============
  # 同步第三方软件仓库run/apk
  echo "🔄 正在同步第三方软件仓库 Cloning run file repo..."
  git clone --depth=1 https://github.com/wukongdaily/apk.git /tmp/store-apk-repo

  # 拷贝 run/x86 下所有 run 文件和apk文件 到 extra-packages 目录
  mkdir -p /home/build/immortalwrt/extra-packages
  cp -r /tmp/store-apk-repo/run/x86/* /home/build/immortalwrt/extra-packages/

  echo "✅ Run files copied to extra-packages:"
  # 解压并拷贝apk到packages目录
  sh shell/apk-prepare-packages.sh
  ls -lah /home/build/immortalwrt/packages/
fi


# 输出调试信息
echo "$(date '+%Y-%m-%d %H:%M:%S') - 开始构建固件..."

# ============= imm仓库内的插件==============
# 定义所需安装的包列表 下列插件你都可以自行删减
PACKAGES=""
PACKAGES="$PACKAGES curl"
PACKAGES="$PACKAGES wireguard-tools luci-proto-wireguard rpcd-mod-wireguard"
PACKAGES="$PACKAGES kmod-tcp-bbr"
PACKAGES="$PACKAGES luci-i18n-diskman-zh-cn"
PACKAGES="$PACKAGES luci-i18n-firewall-zh-cn"
PACKAGES="$PACKAGES luci-theme-argon"
PACKAGES="$PACKAGES luci-app-argon-config"
PACKAGES="$PACKAGES luci-i18n-argon-config-zh-cn"
#25.12
PACKAGES="$PACKAGES luci-i18n-package-manager-zh-cn"
PACKAGES="$PACKAGES luci-i18n-ttyd-zh-cn"
PACKAGES="$PACKAGES openssh-sftp-server"

# 文件管理器
PACKAGES="$PACKAGES luci-i18n-filemanager-zh-cn"
# ======== shell/apk-custom-packages.sh =======
# 合并imm仓库以外的第三方插件 暂时注释
PACKAGES="$PACKAGES $CUSTOM_PACKAGES"


# 判断是否需要编译 Docker 插件
if [ "$INCLUDE_DOCKER" = "yes" ]; then
    PACKAGES="$PACKAGES luci-i18n-dockerman-zh-cn"
    echo "Adding package: luci-i18n-dockerman-zh-cn"
fi

# 若构建openclash 则添加内核
if echo "$PACKAGES" | grep -q "luci-app-openclash"; then
    echo "✅ 已选择 luci-app-openclash，添加 openclash core"
    mkdir -p files/etc/openclash/core
    # Download clash_meta
    META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz"
    wget -qO- $META_URL | tar xOvz > files/etc/openclash/core/clash_meta
    chmod +x files/etc/openclash/core/clash_meta
    # Download GeoIP and GeoSite
    wget -q https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat -O files/etc/openclash/GeoIP.dat
    wget -q https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat -O files/etc/openclash/GeoSite.dat
    # Download latest openclash Client
    URL=$(curl -s https://api.github.com/repos/vernesong/OpenClash/releases/latest \
      | grep "browser_download_url.*apk" \
      | head -n1 \
      | cut -d '"' -f 4)
    echo "OpenClash latest apk: ${URL:-<查询失败,改用原始源包>}"
    if [ -n "$URL" ]; then
        wget -q "$URL" -P /home/build/immortalwrt/packages/ || echo "⚠️ OpenClash apk 下载失败, 使用源内版本"
    else
        echo "⚠️ GitHub API 查询失败(限流), OpenClash 使用 immortalwrt 源内版本"
    fi
    # 关键: 检查 clash core 是否真的下到了, 没有就报警(否则 OpenClash 装了也跑不起来)
    if [ -s files/etc/openclash/core/clash_meta ]; then
        echo "✅ clash_meta core $(du -h files/etc/openclash/core/clash_meta | cut -f1)"
    else
        echo "❌❌ clash_meta core 缺失! OpenClash 将无法启动"
    fi
else
    echo "⚪️ 未选择 luci-app-openclash"
fi

if echo "$PACKAGES" | grep -q "luci-app-ssr-plus"; then
    echo "✅ 已选择 luci-app-ssr-plus，添加 mihomo core"
    mkdir -p files/usr/bin
    # Download mihomo
    MIHOMO_URL="https://github.com/MetaCubeX/mihomo/releases/download/v1.19.24/mihomo-linux-amd64-compatible-v1.19.24.gz"
    mkdir -p files/usr/bin
    wget -qO- "$MIHOMO_URL" | gzip -dc > files/usr/bin/mihomo
    chmod +x files/usr/bin/mihomo
    echo "✅ 已下载 mihomo core"
    ls -lah files/usr/bin
else
    echo "⚪️ 未选择 luci-app-ssr-plus"
fi


# ============= Zongolia 定制: ImmortalWrt 仓库内的直通包 =============
# 应用过滤 (OAF/appfilter)：无 DPI 特征库时只是空壳，2026-12-15 用户要求移除
# imm25.config 基础配置里有 kmod-oaf=m，这里显式覆盖为 not set
# CONFIG_PACKAGE_kmod-oaf is not set
# CONFIG_PACKAGE_appfilter is not set
# CONFIG_PACKAGE_luci-app-appfilter is not set
# CONFIG_PACKAGE_luci-i18n-appfilter-zh-cn is not set

PACKAGES="$PACKAGES luci-app-adguardhome"
# PACKAGES="$PACKAGES luci-app-appfilter luci-i18n-appfilter-zh-cn"
PACKAGES="$PACKAGES luci-app-upnp luci-i18n-upnp-zh-cn"
PACKAGES="$PACKAGES luci-app-mosdns luci-i18n-mosdns-zh-cn"
PACKAGES="$PACKAGES luci-theme-kucat"
PACKAGES="$PACKAGES luci-app-honk"
# run 安装器 (wukongdaily/luci-app-run, 上传运行 .run/.sh/.apk 安装包, 纯LuCI应用无独立端口)
PACKAGES="$PACKAGES luci-app-run"
# KMS 激活服务
PACKAGES="$PACKAGES vlmcsd"
# python3 运行环境 (跑自动化脚本/探测用)
PACKAGES="$PACKAGES python3 python3-pip"

# ============= Zongolia 定制: 主路由能力套件 =============
# 分终端/协议流量统计 (nlbwmon: netlink 计费，按 MAC 归属，不怕 IP 变动)
PACKAGES="$PACKAGES nlbwmon luci-app-nlbwmon luci-i18n-nlbwmon-zh-cn"
# 智能队列限速/缓冲区优化 (sqm: 单终端/接口限速、控 bufferbloat)
PACKAGES="$PACKAGES sqm-scripts luci-app-sqm luci-i18n-sqm-zh-cn"
# 吞吐测速内核 (iperf3 server，供 luci-app-netspeedtest 内网测速调用)
PACKAGES="$PACKAGES iperf3"
# 系统监控/统计图表 (collectd + rrdtool: CPU/内存/流量/负载历史曲线)
PACKAGES="$PACKAGES luci-app-statistics luci-i18n-statistics-zh-cn collectd collectd-mod-cpu collectd-mod-interface collectd-mod-load collectd-mod-memory collectd-mod-network collectd-mod-rrdtool collectd-mod-conntrack"
# 外网测速 LuCI (muink/luci-app-netspeedtest: iperf3 内网 + librespeed 自建 + Ookla speedtest)
PACKAGES="$PACKAGES luci-app-netspeedtest luci-i18n-netspeedtest-zh-cn"
# 按设备指定网关/DNS 的图形界面 (huladabang/luci-app-device-gateway: 表格化"哪台设备走哪个网关"))
# 注意: 这是 ImageBuilder, 只挂载 files/ 不编译 package/ 源码!
# 因此这两个插件不能用 "make image PACKAGES=" 安装(会报 no such package),
# 改为把源码文件直接铺进 FILES_DIR (与 Maofan/BBR 相同的固化方式)。
# conntrack 是官方源包, 保留在 PACKAGES 里正常安装。
PACKAGES="$PACKAGES conntrack"

# ============= Zongolia 定制: 拉取两个 LuCI 插件源码, 稍后铺进 FILES_DIR =============
ZONGOLIA_PLUGINS_OK=""
mkdir -p /tmp/zg-plugins
if git clone --depth 1 https://github.com/huladabang/luci-app-device-gateway.git \
      /tmp/zg-plugins/device-gateway >/dev/null 2>&1 \
   || git clone --depth 1 https://gh-proxy.com/https://github.com/huladabang/luci-app-device-gateway.git \
      /tmp/zg-plugins/device-gateway >/dev/null 2>&1; then
    ZONGOLIA_PLUGINS_OK="$ZONGOLIA_PLUGINS_OK device-gateway"
    echo "✅ device-gateway 源码已拉取"
else
    echo "⚠️ device-gateway 源码拉取失败, 将不固化"
fi
if git clone --depth 1 https://github.com/nightcodex7/luci-app-client-manager.git \
      /tmp/zg-plugins/client-manager >/dev/null 2>&1 \
   || git clone --depth 1 https://gh-proxy.com/https://github.com/nightcodex7/luci-app-client-manager.git \
      /tmp/zg-plugins/client-manager >/dev/null 2>&1; then
    ZONGOLIA_PLUGINS_OK="$ZONGOLIA_PLUGINS_OK client-manager"
    echo "✅ client-manager 源码已拉取"
else
    echo "⚠️ client-manager 源码拉取失败, 将不固化"
fi
echo "ZONGOLIA_PLUGINS_OK=$ZONGOLIA_PLUGINS_OK"

# ============= Zongolia 定制: luci-app-netspeedtest 预编译 apk (sirpdboy) =============
# 提供: 内网 Homebox 网页测速 / 内网 iperf3 吞吐 / 外网 Ookla speedtest.net，带实时日志
if echo "$PACKAGES $CUSTOM_PACKAGES" | grep -q "luci-app-netspeedtest"; then
    echo "✅ 正在下载 netspeedtest apk 套装..."
    NS_URL=$(curl -s https://api.github.com/repos/sirpdboy/netspeedtest/releases/latest \
      | grep -o "https://[^\"]*SNAPSHOT-x86_64.tar.gz" | head -n1)
    if [ -n "$NS_URL" ] && wget -qO /tmp/nspeed.tgz "$NS_URL"; then
        tar xzf /tmp/nspeed.tgz -C /tmp
        find /tmp/packages_ci -name "*.apk" -exec cp {} /home/build/immortalwrt/packages/ \;
        echo "✅ netspeedtest apk 已加入 packages/:"
        ls /home/build/immortalwrt/packages/ | grep -E "netspeedtest|speedtest|homebox" | sed 's/^/  ↓ /'
    else
        echo "❌ netspeedtest 下载失败(GitHub API 限流?), 从包列表移除"
        PACKAGES=$(echo "$PACKAGES" | sed 's/ *luci-app-netspeedtest//g; s/ *luci-i18n-netspeedtest-zh-cn//g')
    fi
    rm -rf /tmp/nspeed.tgz /tmp/packages_ci
fi

# ============= Zongolia 定制: kucat 主题 (sirpdboy SNAPSHOT 预编译 apk) =============
if echo "$PACKAGES $CUSTOM_PACKAGES" | grep -q "luci-theme-kucat"; then
    echo "✅ 正在下载 kucat 主题 apk..."
    KUCAT_URL=$(curl -s https://api.github.com/repos/sirpdboy/luci-theme-kucat/releases/latest \
      | grep -o "https://[^\"]*SNAPSHOT-x86_64.tar.gz" | head -n1)
    if [ -n "$KUCAT_URL" ] && wget -qO /tmp/kucat.tgz "$KUCAT_URL"; then
        tar xzf /tmp/kucat.tgz -C /tmp
        find /tmp/packages_ci -name "*.apk" -exec cp {} /home/build/immortalwrt/packages/ \;
        echo "✅ kucat apk 已加入 packages/"
    else
        echo "❌ kucat 下载失败(GitHub API 限流?), 从包列表移除"
        PACKAGES=$(echo "$PACKAGES" | sed 's/ *luci-theme-kucat//g')
    fi
    rm -rf /tmp/kucat.tgz /tmp/packages_ci
fi

# ============= Zongolia 定制: honk (kenzok8/openwrt-honk 稳定通道 apk, 需内核6.12) =============
if echo "$PACKAGES $CUSTOM_PACKAGES" | grep -q "luci-app-honk"; then
    echo "✅ 正在下载 honk 一体包 apk..."
    REL_JSON=$(curl -s https://api.github.com/repos/kenzok8/openwrt-honk/releases/latest \
      | grep -o "https://[^\"]*\(honk\|luci-app-honk\)-[^\"]*x86_64.apk" | sort -u)
    HONK_OK=0
    for u in $REL_JSON; do
        wget -q "$u" -P /home/build/immortalwrt/packages/ && HONK_OK=1 && echo "  ↓ $(basename $u)"
    done
    # apk 索引按文件名解析包名, 去掉 -x86_64 后缀避免 "package mentioned in index not found"
    for f in /home/build/immortalwrt/packages/*x86_64.apk; do
        [ -e "$f" ] && mv "$f" "${f/-x86_64.apk/.apk}" && echo "  重命名: $(basename ${f/-x86_64.apk/.apk})"
    done
    if [ "$HONK_OK" = "0" ]; then
        echo "❌ honk 下载失败(GitHub API 限流?), 从包列表移除"
        PACKAGES=$(echo "$PACKAGES" | sed 's/ *luci-app-honk//g')
    fi
fi

# ============= Zongolia 定制: kmod-tcp-bbr（长期硬性要求，每版必带）=============
# 拥塞控制 BBR：PACKAGES 已在上方加入 kmod-tcp-bbr；sysctl 默认启用见 FILES 段 99-zongolia-bbr。
# cubic 为内核内置默认，保留；此处不重复追加。

# ============= Zongolia 定制: luci-app-run 预编译 apk (wukongdaily) =============
if echo "$PACKAGES $CUSTOM_PACKAGES" | grep -q "luci-app-run"; then
    echo "✅ 正在下载 luci-app-run apk..."
    RUN_URL=$(curl -s https://api.github.com/repos/wukongdaily/luci-app-run/releases/latest \
      | grep -o "https://[^\"]*luci-app-run-[0-9.]*-r[0-9]*\.apk" | head -n1)
    # 前面 extra-packages 若已 cp 到 packages/ 就直接用, 不再依赖 API
    if ls /home/build/immortalwrt/packages/luci-app-run-*.apk >/dev/null 2>&1; then
        echo "✅ luci-app-run 已由 extra-packages 提供: $(ls /home/build/immortalwrt/packages/luci-app-run-*.apk)"
    elif [ -n "$RUN_URL" ] && wget -q "$RUN_URL" -P /home/build/immortalwrt/packages/; then
        echo "  ↓ $(basename $RUN_URL)"
    else
        echo "❌ luci-app-run 不可得, 从包列表移除"
        PACKAGES=$(echo "$PACKAGES" | sed 's/ *luci-app-run//g')
    fi
fi

# ============= Zongolia 定制: 装机初始化套件 (2026-12-04 踩坑全记录) =============
FILES_DIR="/home/build/immortalwrt/files"
mkdir -p "$FILES_DIR/etc/uci-defaults" "$FILES_DIR/usr/share/honk/zashboard" "$FILES_DIR/etc/rc.local.d"

# ============= Zongolia 定制: 把两个 LuCI 插件铺进 FILES_DIR =============
# ImageBuilder 不编译 package/ 源码, 只能靠 files/ 直接烧进固件。
# 目录映射: client-manager 的 root/ → /, htdocs/ → /www; device-gateway 的 tree → /
case " $ZONGOLIA_PLUGINS_OK " in
  *" client-manager "*)
    CM=/tmp/zg-plugins/client-manager
    echo "✅ 固化 client-manager 到 FILES_DIR"
    mkdir -p "$FILES_DIR/usr/libexec/rpcd" "$FILES_DIR/usr/share/rpcd/acl.d" \
             "$FILES_DIR/usr/share/luci/menu.d" "$FILES_DIR/etc/uci-defaults" \
             "$FILES_DIR/www/luci-static/resources/view/clientmanager" "$FILES_DIR/tmp/clientmanager"
    cp -f "$CM/root/usr/libexec/rpcd/luci.clientmanager" "$FILES_DIR/usr/libexec/rpcd/" 2>/dev/null
    chmod 755 "$FILES_DIR/usr/libexec/rpcd/luci.clientmanager" 2>/dev/null
    cp -f "$CM/root/usr/share/rpcd/acl.d/luci-app-client-manager.json" "$FILES_DIR/usr/share/rpcd/acl.d/" 2>/dev/null
    cp -f "$CM/root/etc/uci-defaults/luci-app-client-manager" "$FILES_DIR/etc/uci-defaults/" 2>/dev/null
    chmod 755 "$FILES_DIR/etc/uci-defaults/luci-app-client-manager" 2>/dev/null
    # JS 与 menu 文档: 若仓库已有中文汉化版(files/www/... 与 files/usr/share/luci/menu.d), 以其为准, 不用上游英文覆盖
    if [ -f "$FILES_DIR/www/luci-static/resources/view/clientmanager/wifi.js" ] && \
       grep -q '客户端管理\|首页\|概览' "$FILES_DIR/www/luci-static/resources/view/clientmanager/wifi.js" 2>/dev/null; then
      echo "✅ client-manager 使用仓库中文汉化版 JS/menu (跳过上游英文)"
      if [ -f "$FILES_DIR/usr/share/luci/menu.d/luci-app-client-manager.json" ] && \
         grep -q '客户端' "$FILES_DIR/usr/share/luci/menu.d/luci-app-client-manager.json" 2>/dev/null; then
        :
      else
        cp -f "$CM/root/usr/share/luci/menu.d/luci-app-client-manager.json" "$FILES_DIR/usr/share/luci/menu.d/" 2>/dev/null
      fi
    else
      cp -f "$CM/root/usr/share/luci/menu.d/luci-app-client-manager.json" "$FILES_DIR/usr/share/luci/menu.d/" 2>/dev/null
      cp -f "$CM"/htdocs/luci-static/resources/view/clientmanager/*.js "$FILES_DIR/www/luci-static/resources/view/clientmanager/" 2>/dev/null
    fi
    chmod 644 "$FILES_DIR"/www/luci-static/resources/view/clientmanager/*.js 2>/dev/null
    ;;
esac
case " $ZONGOLIA_PLUGINS_OK " in
  *" device-gateway "*)
    DG=/tmp/zg-plugins/device-gateway
    echo "✅ 固化 device-gateway 到 FILES_DIR"
    mkdir -p "$FILES_DIR/etc/init.d" "$FILES_DIR/etc/config" "$FILES_DIR/usr/libexec" \
             "$FILES_DIR/usr/share/ucitrack" "$FILES_DIR/usr/share/rpcd/acl.d" \
             "$FILES_DIR/usr/share/luci/menu.d" "$FILES_DIR/www/luci-static/resources/view/device-gateway"
    cp -f "$DG/root/etc/init.d/device-gateway" "$FILES_DIR/etc/init.d/" 2>/dev/null
    chmod 755 "$FILES_DIR/etc/init.d/device-gateway" 2>/dev/null
    cp -f "$DG/root/etc/config/device-gateway" "$FILES_DIR/etc/config/" 2>/dev/null
    cp -f "$DG/root/usr/libexec/device-gateway-sync" "$FILES_DIR/usr/libexec/" 2>/dev/null
    chmod 755 "$FILES_DIR/usr/libexec/device-gateway-sync" 2>/dev/null
    cp -f "$DG/root/usr/share/ucitrack/luci-app-device-gateway.json" "$FILES_DIR/usr/share/ucitrack/" 2>/dev/null
    cp -f "$DG/root/usr/share/rpcd/acl.d/luci-app-device-gateway.json" "$FILES_DIR/usr/share/rpcd/acl.d/" 2>/dev/null
    cp -f "$DG/root/usr/share/luci/menu.d/luci-app-device-gateway.json" "$FILES_DIR/usr/share/luci/menu.d/" 2>/dev/null
    cp -f "$DG"/htdocs/luci-static/resources/view/device-gateway/rules.js "$FILES_DIR/www/luci-static/resources/view/device-gateway/" 2>/dev/null
    chmod 644 "$FILES_DIR/www/luci-static/resources/view/device-gateway/rules.js" 2>/dev/null
    ;;
esac
# rpcd/uhttpd 需在首次启动时重读新 ACL/菜单 (uci-defaults 里做)
cat > "$FILES_DIR/etc/uci-defaults/98-zongolia-plugins-init" <<'EOS'
#!/bin/sh
# 重启 rpcd/uhttpd 让固化的 LuCI 插件菜单与 ACL 生效
/etc/init.d/rpcd restart >/dev/null 2>&1
/etc/init.d/uhttpd restart >/dev/null 2>&1
exit 0
EOS
chmod 755 "$FILES_DIR/etc/uci-defaults/98-zongolia-plugins-init"

# --- 1) honk 新版机制修复: include system.dae + initialized + clash api secret ---
cat > "$FILES_DIR/etc/uci-defaults/99-zongolia-honk" <<'EOS'
#!/bin/sh
# honk 机制修复: initialized=1 (不设这个 honk 拒绝启动)
uci -q set honk.main.enabled='1' || uci -q set honk.config.enabled='1'
uci -q set honk.main.initialized='1'
uci -q rename honk.config=main 2>/dev/null
[ -n "$(uci -q get honk.main.clash_api_secret)" ] || uci set honk.main.clash_api_secret="honk$(head -c 4 /dev/urandom | md5sum | cut -c1-6)"
uci -q set honk.main.clash_api_enabled='1'
uci -q set honk.main.clash_api_port='9090'
uci commit honk
# config.dae 末尾必须有 include { system.dae }，否则 9527/9090 不监听
CFG=/etc/honk/config.dae
if [ -f "$CFG" ] && ! grep -q 'include {' "$CFG"; then
    printf '\ninclude {\n    system.dae\n}\n' >> "$CFG"
fi
# system.dae 必须 0600，否则校验失败
[ -f /etc/honk/system.dae ] && chmod 600 /etc/honk/system.dae
# config.dae 里不能有 experimental.native_api（与 system.dae 重复，校验冲突）
if [ -f "$CFG" ]; then
    python3 - <<'PY' 2>/dev/null || sed -i '/native_api {/,/    }/d' "$CFG"
import re
p='/etc/honk/config.dae'
t=open(p).read()
t2=re.sub(r'    native_api \{.*?\n    \}\n', '', t, flags=re.S)
open(p,'w').write(t2)
PY
fi
exit 0
EOS
chmod +x "$FILES_DIR/etc/uci-defaults/99-zongolia-honk"
# honk 默认不启用 (旁路由202/207不需要; STUN/DDNS 会被 dae 劫持)。构建时 ENABLE_HONK=yes 则保持启用
if [ "${ENABLE_HONK:-no}" != "yes" ]; then
    sed -i "s/honk.main.enabled='1'/honk.main.enabled='0'/; s/honk.config.enabled='1'/honk.config.enabled='0'/" "$FILES_DIR/etc/uci-defaults/99-zongolia-honk"
fi

# --- 2) zashboard 预装 (feed 里无此包, 手动部署) ---
ZASH_URL=$(curl -s https://api.github.com/repos/Zephyruso/zashboard/releases/latest \
  | grep -o "https://[^\"]*releases/download/[^\"]*/dist\.zip" | head -n1)
if [ -n "$ZASH_URL" ] && wget -qO /tmp/zash.zip "$ZASH_URL"; then
    apk add unzip >/dev/null 2>&1 || true
    unzip -oq /tmp/zash.zip -d /tmp/zash_x 2>/dev/null
    if [ -d /tmp/zash_x/dist ]; then cp -a /tmp/zash_x/dist/. "$FILES_DIR/usr/share/honk/zashboard/"; rm -rf /tmp/zash_x
    else cp -a /tmp/zash_x/. "$FILES_DIR/usr/share/honk/zashboard/"; rm -rf /tmp/zash_x; fi
    echo "✅ zashboard 已预装"
else
    echo "⚠️ zashboard 下载失败, 跳过"
fi

# --- 3) honk geodata 预置 (首次启动免下载, gh-proxy 偶发 TLS 切断; 路径=DAE_LOCATION_ASSET) ---
GD_URL="https://gh-proxy.com/https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/release"
mkdir -p "$FILES_DIR/usr/share/v2ray"
wget -qO "$FILES_DIR/usr/share/v2ray/geosite.dat" "$GD_URL/geosite.dat" && echo "✅ geosite.dat 预置"
wget -qO "$FILES_DIR/usr/share/v2ray/geoip.dat" "$GD_URL/geoip.dat" && echo "✅ geoip.dat 预置"

# --- 4) docker data-root 修复 (overlay 上叠 overlay 必挂) ---
cat > "$FILES_DIR/etc/uci-defaults/99-zongolia-docker" <<'EOS'
#!/bin/sh
uci -q set dockerd.globals.data_root='/mnt/docker'
uci commit dockerd
# rc.local 挂真实 f2fs (loop0=rootfs_data) 到 /mnt/docker
if ! grep -q 'mount /dev/loop0 /mnt/docker' /etc/rc.local 2>/dev/null; then
    sed -i 's/^exit 0/mount \/dev\/loop0 \/mnt\/docker 2>\/dev\/null\nexit 0/' /etc/rc.local
fi
exit 0
EOS
chmod +x "$FILES_DIR/etc/uci-defaults/99-zongolia-docker"

# --- 4.5) MaoFan 主题 (v1.2.0 三件套 ipk，官方 apk 固件的通用解包模式) ---
# 官方 release 只有 .ipk，25.12 apk 固件上 install.sh 也是直接解包 data.tar.gz 到 /
# 这里用 ImageBuilder FILES 机制做同样的事，绕过 apk/ipk 包管理器差异。
MAOFAN_VER="1.2.0"
MAOFAN_TAG="v${MAOFAN_VER}"
MAOFAN_PKGS="maofan-data luci-app-maofan luci-theme-maofan"
MAOFAN_OK=1
mkdir -p /tmp/maofan-unpack
for p in $MAOFAN_PKGS; do
    PKG_FILE="${p}_${MAOFAN_VER}-r1_all.ipk"
    PKG_URL="https://github.com/huladabang/luci-theme-maofan/releases/download/${MAOFAN_TAG}/${PKG_FILE}"
    if wget -qO "/tmp/${PKG_FILE}" "$PKG_URL"; then
        rm -rf /tmp/maofan-unpack/*
        tar -xzf "/tmp/${PKG_FILE}" -C /tmp/maofan-unpack
        if [ -f /tmp/maofan-unpack/data.tar.gz ]; then
            tar -xzf /tmp/maofan-unpack/data.tar.gz -C "$FILES_DIR"
            echo "✅ MaoFan ${p} 已解包进 FILES"
        else
            echo "⚠️ MaoFan ${p} 缺少 data.tar.gz, 跳过"
            MAOFAN_OK=0
        fi
    else
        echo "⚠️ MaoFan ${p} 下载失败, 跳过"
        MAOFAN_OK=0
    fi
done
# maofan-stun 零依赖二进制 (按架构选 x86_64；uci-defaults 只注册主题, 不改默认)
if [ "$MAOFAN_OK" = "1" ] && [ -d "$FILES_DIR/usr/libexec" ]; then
    STUN_URL="https://github.com/huladabang/luci-theme-maofan/releases/download/${MAOFAN_TAG}/maofan-stun-linux-amd64"
    wget -qO "$FILES_DIR/usr/libexec/maofan-stun" "$STUN_URL" && chmod +x "$FILES_DIR/usr/libexec/maofan-stun" \
        && echo "✅ maofan-stun (amd64) 已预置"
fi

# --- 5) 默认主题 MaoFan (装机首开即用 MaoFan；argon 保留可切换) ---
# Maofan 的 30-luci-theme-maofan 只注册 luci.themes.Maofan=/luci-static/maofan，不切默认
# 默认主题真正的位置是 config core main 的 luci.main.mediaurlbase（实测机器现值 aurora）
# ucidefaults 按文件名序 30→99，本脚本后执行覆盖，确保首开即 MaoFan
cat > "$FILES_DIR/etc/uci-defaults/99-zongolia-theme" <<'EOS'
#!/bin/sh
uci -q set luci.main.mediaurlbase='/luci-static/maofan'
uci -q set luci.themes.mediaurlbase='/luci-static/maofan'
uci commit luci
exit 0
EOS
chmod +x "$FILES_DIR/etc/uci-defaults/99-zongolia-theme"

# BBR 拥塞控制（长期要求：每版固件必带）
cat > "$FILES_DIR/etc/uci-defaults/99-zongolia-bbr" <<'EOS'
#!/bin/sh
cat > /etc/sysctl.d/90-bbr.conf <<'SYSEOF'
net.core.default_qdisc=fq
net.ipv4.tcp_congestion_control=bbr
net.ipv4.tcp_available_congestion_control=cubic reno bbr
SYSEOF
EOS
chmod +x "$FILES_DIR/etc/uci-defaults/99-zongolia-bbr"

# --- 5) LAN 交互式设置 (仿 iStoreOS quickstart: 首次开机控制台输入 lansetup) ---
mkdir -p "$FILES_DIR/usr/bin" "$FILES_DIR/etc/profile.d"
cat > "$FILES_DIR/usr/bin/lansetup" <<'EOS'
#!/bin/sh
# 交互式设置 LAN IP/掩码/网关/DNS (仿 iStoreOS quickstart)
echo "=== LAN 网络设置 (直接回车=保持现状) ==="
CUR_IP=$(uci -q get network.lan.ipaddr || echo '')
CUR_NM=$(uci -q get network.lan.netmask || echo '255.255.255.0')
CUR_GW=$(uci -q get network.lan.gateway || echo '')
CUR_DNS=$(uci -q get network.lan.dns || echo '')
printf "IP 地址   [%s]: " "$CUR_IP"; read IP
printf "子网掩码  [%s]: " "$CUR_NM"; read NM
printf "网关      [%s]: " "$CUR_GW"; read GW
printf "DNS       [%s]: " "$CUR_DNS"; read DNS
IP=${IP:-$CUR_IP}; NM=${NM:-$CUR_NM}; GW=${GW:-$CUR_GW}; DNS=${DNS:-$CUR_DNS}
case "$IP" in ''|*[!.0-9]*) echo "❌ IP 无效"; exit 1;; esac
uci set network.lan.proto='static'
uci set network.lan.ipaddr="$IP"
uci set network.lan.netmask="$NM"
[ -n "$GW" ] && uci set network.lan.gateway="$GW"
[ -n "$DNS" ] && uci set network.lan.dns="$DNS"
uci commit network
echo "✅ 已保存: $IP/$NM 网关=$GW DNS=$DNS"
echo "⚠️ 3 秒后重启网络, SSH 会断开, 请用新 IP 重连..."
sleep 3
/etc/init.d/network restart
EOS
chmod +x "$FILES_DIR/usr/bin/lansetup"
cat > "$FILES_DIR/etc/profile.d/99-lansetup-tip.sh" <<'EOS'
echo "💡 首次使用请运行: lansetup  设置 LAN 静态 IP/掩码/网关/DNS"
EOS

# --- 6) lucky 大吉 (单二进制+procd init, 配置目录 /etc/lucky, 面板 16601) ---
LUCKY_URL=$(curl -s https://api.github.com/repos/gdy666/lucky/releases/latest \
  | grep -o "https://[^\"]*lucky_[0-9.]*_Linux_x86_64\.tar\.gz" | head -n1)
if [ -n "$LUCKY_URL" ] && wget -qO /tmp/lucky.tgz "$LUCKY_URL"; then
    tar -xzf /tmp/lucky.tgz -C /tmp/ && find /tmp -maxdepth 2 -name lucky -type f -exec cp {} "$FILES_DIR/usr/bin/lucky" \; && chmod +x "$FILES_DIR/usr/bin/lucky"
    echo "✅ lucky 已预装 ($(du -h $FILES_DIR/usr/bin/lucky | cut -f1))"
else
    echo "⚠️ lucky 下载失败, 跳过"
fi
cat > "$FILES_DIR/etc/init.d/lucky" <<'EOS'
#!/bin/sh /etc/rc.common
USE_PROCD=1
START=99
STOP=15
start_service() {
    procd_open_instance
    procd_set_param command /usr/bin/lucky -cd /etc/lucky
    procd_set_param respawn 3600 5 0
    procd_set_param stdout 1
    procd_set_param stderr 1
    procd_close_instance
}
EOS
chmod +x "$FILES_DIR/etc/init.d/lucky"
cat > "$FILES_DIR/etc/config/lucky" <<'EOS'
config lucky 'lucky'
	option logger '1'
	option port '16601'
	option configdir '/etc/lucky'
	option enabled '1'
EOS

# 构建镜像
echo "$(date '+%Y-%m-%d %H:%M:%S') - Building image with the following packages:"
echo "$PACKAGES"

make image PROFILE="generic" PACKAGES="$PACKAGES" FILES="/home/build/immortalwrt/files" ROOTFS_PARTSIZE=$PROFILE

if [ $? -ne 0 ]; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: Build failed!"
    exit 1
fi

echo "$(date '+%Y-%m-%d %H:%M:%S') - Build completed successfully."
