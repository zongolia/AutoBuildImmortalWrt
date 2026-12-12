module("luci.controller.v6whitelist", package.seeall)

function index()
	local page = entry({"admin", "network", "v6whitelist"}, template("v6whitelist"), _("IPv6 终端白名单"), 65)
	page.dependent = true
	page.acl_depends = { "luci-app-v6whitelist" }

	entry({"admin", "network", "v6whitelist", "leases"}, call("leases_json"), nil).leaf = true
	entry({"admin", "network", "v6whitelist", "toggle"}, call("toggle"), nil).leaf = true
	entry({"admin", "network", "v6whitelist", "status"}, call("status"), nil).leaf = true
end

function leases_json()
	luci.http.prepare_content("application/json")
	luci.http.write(luci.util.exec("/usr/bin/v6whitelist --leases-json 2>/dev/null"))
end

function status()
	luci.http.prepare_content("application/json")
	local enabled = luci.model.uci.cursor():get("v6whitelist", "@global[0]", "enabled") or "1"
	local lanif = luci.model.uci.cursor():get("v6whitelist", "@global[0]", "lan_ifname") or "br-lan"
	luci.http.write_json({
		enabled = enabled,
		lan_ifname = lanif,
		macs = luci.util.exec("/usr/bin/v6whitelist --list 2>/dev/null")
	})
end

function toggle()
	local mac = luci.http.formvalue("mac") or ""
	local action = luci.http.formvalue("action") or "add"
	luci.http.prepare_content("application/json")
	if not mac:match("^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$") then
		luci.http.write_json({ ok = false, msg = "MAC 格式错误" })
		return
	end
	-- mac 已通过严格 hex 校验，无注入风险，不需额外 quoting
	local cmd = "/usr/bin/v6whitelist --" .. (action == "remove" and "remove" or "add") ..
		" " .. mac .. " 2>&1"
	luci.http.write_json({ ok = true, output = luci.util.exec(cmd) })
end
