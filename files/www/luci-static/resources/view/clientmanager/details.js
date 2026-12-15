/* SPDX-License-Identifier: Apache-2.0 */
/* Copyright (C) 2026 Tuhin Garai <tuhin@nightcode.org> */

'use strict';
'require view';
'require rpc';
'require ui';
'require dom';

var callGetClientDetail = rpc.declare({
	object: 'luci.clientmanager',
	method: 'getClientDetail',
	params: ['mac'],
	expect: { client: {} }
});

var callSetFirewallRule = rpc.declare({
	object: 'luci.clientmanager',
	method: 'setFirewallRule',
	params: ['mac', 'action']
});

var callGetFirewallRules = rpc.declare({
	object: 'luci.clientmanager',
	method: 'getFirewallRules',
	expect: { rules: [] }
});

var callGetStatus = rpc.declare({
	object: 'luci.clientmanager',
	method: 'getStatus',
	expect: { mem_total_mb: 0, mem_free_mb: 0, low_resource: false }
});

var callGetSpeedLimits = rpc.declare({
	object: 'luci.clientmanager',
	method: 'getSpeedLimits',
	expect: { limits: [] }
});

var callSetSpeedLimit = rpc.declare({
	object: 'luci.clientmanager',
	method: 'setSpeedLimit',
	params: ['mac', 'ip', 'download_val', 'download_unit', 'upload_val', 'upload_unit']
});

var callDeleteSpeedLimit = rpc.declare({
	object: 'luci.clientmanager',
	method: 'deleteSpeedLimit',
	params: ['mac']
});

function getMac() {
	var macPattern = /([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})/;

	var path = L.env.requestpath || [];
	var idx = path.indexOf('details');
	if (idx > -1 && path.length > idx + 1) {
		var pMac = decodeURIComponent(path.slice(idx + 1).join(':'));
		var m1 = pMac.match(macPattern);
		if (m1) return m1[0].toUpperCase();
	}

	if (window.location.search) {
		var params = new URLSearchParams(window.location.search);
		var qMac = params.get('mac');
		if (qMac) {
			var m2 = decodeURIComponent(qMac).match(macPattern);
			if (m2) return m2[0].toUpperCase();
		}
	}

	if (window.location.hash) {
		var hash = decodeURIComponent(window.location.hash).replace(/^#/, '');
		var m3 = hash.match(macPattern);
		if (m3) return m3[0].toUpperCase();
	}

	if (window.location.pathname) {
		var m4 = decodeURIComponent(window.location.pathname).match(macPattern);
		if (m4) return m4[0].toUpperCase();
	}

	return '';
}

function formatRadioFreq(freq, ifName) {
	if (!freq) {
		var lower = (ifName || '').toLowerCase();
		if (lower.indexOf('phy0') > -1 || lower.indexOf('wlan0') > -1 || lower.indexOf('ra0') > -1)
			return '2.4 GHz';
		if (lower.indexOf('phy1') > -1 || lower.indexOf('wlan1') > -1 || lower.indexOf('ra1') > -1)
			return '5 GHz';
		if (lower.indexOf('phy2') > -1 || lower.indexOf('wlan2') > -1)
			return '6 GHz';
		return '';
	}
	var num = parseFloat(freq);
	if (!isNaN(num) && num > 100) {
		return (num / 1000).toFixed(3) + ' GHz';
	}
	return freq;
}

function formatIfaceName(ifName, isWireless, ssid, freq) {
	if (!ifName) return '—';
	if (!isWireless) return ifName;

	var radioFreq = formatRadioFreq(freq, ifName);

	if (ssid && radioFreq) {
		return ifName + '(' + ssid + '(' + radioFreq + '))';
	} else if (ssid) {
		return ifName + '(' + ssid + ')';
	} else if (radioFreq) {
		return ifName + '(' + radioFreq + ')';
	}

	return ifName;
}

function formatLimitString(val, unit) {
	var num = parseFloat(val);
	if (!isNaN(num) && num > 0) {
		return num + ' ' + (unit || 'Mbps');
	}
	return 'Unlimited';
}

return view.extend({
	load: function() {
		var mac = getMac();
		if (!mac) return Promise.resolve([{}, [], {}, []]);
		return Promise.all([
			callGetClientDetail(mac),
			callGetFirewallRules(),
			callGetStatus().catch(function() { return { low_resource: false }; }),
			callGetSpeedLimits().catch(function() { return { limits: [] }; })
		]);
	},

	render: function(data) {
		var mac = getMac();
		if (!mac) {
			return E('div', { 'class': 'cbi-map' }, [
				E('h2', {}, _('设备详情')),
				E('p', {}, _('未选择设备。')),
				E('a', { 'href': L.url('admin/clientmanager/dashboard') },
					_('← 返回客户端列表'))
			]);
		}

		var client = data[0] || {};
		var fwRules = data[1] || [];
		var sysStatus = data[2] || {};
		var speedLimits = (data[3] && data[3].limits) ? data[3].limits : [];

		var cleanMac = mac.replace(/:/g, '').toUpperCase();

		var currentLimit = speedLimits.find(function(l) {
			return l.mac && l.mac.replace(/:/g, '').toUpperCase() === cleanMac;
		}) || { download_val: '0', download_unit: 'Mbps', upload_val: '0', upload_unit: 'Mbps' };

		var isBlocked = fwRules.some(function(r) {
			return r.src_mac && r.src_mac.replace(/:/g, '').toUpperCase() === cleanMac &&
				r.target === 'REJECT';
		});

		var pageTitle = client.hostname ? (client.hostname + ' (' + mac + ')') : mac;

		var blockBtn = E('button', {
			'class': isBlocked ? 'cbi-button cbi-button-apply' : 'cbi-button cbi-button-negative',
			'click': function() {
				var action = isBlocked ? 'unblock' : 'block';
				ui.showModal(_('确认'), [
					E('p', {},
						isBlocked
							? _('允许此设备访问互联网？')
							: _('阻止此设备访问互联网？')),
					E('div', { 'class': 'right' }, [
						E('button', {
							'class': 'cbi-button',
							'click': ui.hideModal
						}, _('取消')),
						' ',
						E('button', {
							'class': 'cbi-button cbi-button-negative',
							'click': function() {
								ui.hideModal();
								callSetFirewallRule(mac, action).then(function() {
									window.location.reload();
								});
							}
						}, isBlocked ? _('解除阻止') : _('阻止'))
					])
				]);
			}
		}, isBlocked ? _('🔓 解除上网阻止') : _('⛔ 阻止上网'));

		var dlInput = E('input', {
			'type': 'number',
			'class': 'cbi-input-text',
			'style': 'width:120px;margin-right:8px;',
			'placeholder': 'Unlimited',
			'min': '0',
			'step': 'any',
			'value': (parseFloat(currentLimit.download_val) > 0) ? currentLimit.download_val : ''
		});

		var dlUnitSelect = E('select', { 'class': 'cbi-input-select cm-dropdown', 'style': 'width:100px;' }, [
			E('option', { 'value': 'Mbps', 'selected': (currentLimit.download_unit === 'Mbps' || !currentLimit.download_unit) ? true : null }, 'Mbps'),
			E('option', { 'value': 'MBps', 'selected': currentLimit.download_unit === 'MBps' ? true : null }, 'MBps'),
			E('option', { 'value': 'Kbps', 'selected': currentLimit.download_unit === 'Kbps' ? true : null }, 'Kbps'),
			E('option', { 'value': 'KBps', 'selected': currentLimit.download_unit === 'KBps' ? true : null }, 'KBps')
		]);

		var ulInput = E('input', {
			'type': 'number',
			'class': 'cbi-input-text',
			'style': 'width:120px;margin-right:8px;',
			'placeholder': 'Unlimited',
			'min': '0',
			'step': 'any',
			'value': (parseFloat(currentLimit.upload_val) > 0) ? currentLimit.upload_val : ''
		});

		var ulUnitSelect = E('select', { 'class': 'cbi-input-select cm-dropdown', 'style': 'width:100px;' }, [
			E('option', { 'value': 'Mbps', 'selected': (currentLimit.upload_unit === 'Mbps' || !currentLimit.upload_unit) ? true : null }, 'Mbps'),
			E('option', { 'value': 'MBps', 'selected': currentLimit.upload_unit === 'MBps' ? true : null }, 'MBps'),
			E('option', { 'value': 'Kbps', 'selected': currentLimit.upload_unit === 'Kbps' ? true : null }, 'Kbps'),
			E('option', { 'value': 'KBps', 'selected': currentLimit.upload_unit === 'KBps' ? true : null }, 'KBps')
		]);

		var applySpeedLimitAction = function(dlVal, dlUnit, ulVal, ulUnit) {
			callSetSpeedLimit(mac, client.ip || '', dlVal, dlUnit, ulVal, ulUnit).then(function() {
				ui.addNotification(null, E('p', {}, _('已为 %s 保存带宽限制。').format(mac)), 'info');
				window.location.reload();
			});
		};

		var onSaveSpeedLimit = function() {
			var dlVal = dlInput.value.trim();
			var dlUnit = dlUnitSelect.value;
			var ulVal = ulInput.value.trim();
			var ulUnit = ulUnitSelect.value;

			if (sysStatus.low_resource || (sysStatus.mem_total_mb > 0 && sysStatus.mem_total_mb < 128)) {
				ui.showModal(_('硬件性能警告'), [
					E('div', { 'style': 'color:#e67e22;font-weight:bold;font-size:1.1em;margin-bottom:8px;' },
						_('⚠️ 内存 / CPU 性能警告')),
					E('p', {},
						_('您的路由器硬件内存有限（检测到 %s MB RAM）。启用每客户端带宽限制会强制进行数据包检查，绕过硬件流卸载，这可能会在网络使用高峰时增加 CPU 负载。').format(sysStatus.mem_total_mb || '<128')),
					E('p', {},
						_('Are you sure you want to customize this client\'s bandwidth limit?')),
					E('div', { 'class': 'right', 'style': 'margin-top:16px;' }, [
						E('button', {
							'class': 'cbi-button',
							'click': ui.hideModal
						}, _('取消')),
						' ',
						E('button', {
							'class': 'cbi-button cbi-button-action',
							'click': function() {
								ui.hideModal();
								applySpeedLimitAction(dlVal, dlUnit, ulVal, ulUnit);
							}
						}, _('仍要继续（忽略警告）'))
					])
				]);
			} else {
				applySpeedLimitAction(dlVal, dlUnit, ulVal, ulUnit);
			}
		};

		var removeSpeedLimit = function() {
			callDeleteSpeedLimit(mac).then(function() {
				ui.addNotification(null, E('p', {}, _('已移除限速。')), 'info');
				window.location.reload();
			});
		};

		var applyLimitBtn = E('button', {
			'class': 'cbi-button cbi-button-save',
			'click': onSaveSpeedLimit
		}, _('保存限速'));

		var removeLimitBtn = E('button', {
			'class': 'cbi-button cbi-button-remove',
			'style': 'margin-left:8px;',
			'click': removeSpeedLimit
		}, _('移除限速'));

		var formattedIface = formatIfaceName(client.interface, client.wireless, client.ssid, client.freq);

		var hasLimit = (parseFloat(currentLimit.download_val) > 0) || (parseFloat(currentLimit.upload_val) > 0);

		var infoTable = E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'width:160px;font-weight:bold' },
					_('MAC 地址')),
				E('td', { 'class': 'td' }, E('code', {}, mac))
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('IPv4 地址')),
				E('td', { 'class': 'td' }, client.ip || '—')
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('IPv6 地址')),
				E('td', { 'class': 'td' }, client.ip6 ? E('code', { 'style': 'font-size:0.85em;' }, client.ip6) : '—')
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('主机名')),
				E('td', { 'class': 'td' }, client.hostname || '—')
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('连接接口')),
				E('td', { 'class': 'td' }, formattedIface)
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('信号强度')),
				E('td', { 'class': 'td' },
					client.wireless ? (client.signal ? client.signal + ' dBm' : '—') : _('有线连接'))
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('互联网访问')),
				E('td', { 'class': 'td' },
					isBlocked
						? E('span', { 'style': 'color:#e74c3c' }, _('⛔ 已阻止'))
						: E('span', { 'style': 'color:#27ae60' }, _('✓ 允许')))
			]),
			E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'font-weight:bold' },
					_('已配置的限速')),
				E('td', { 'class': 'td' },
					hasLimit
						? ('⬇ DL: ' + formatLimitString(currentLimit.download_val, currentLimit.download_unit) +
						   ' / ⬆ UL: ' + formatLimitString(currentLimit.upload_val, currentLimit.upload_unit))
						: _('不限'))
			])
		]);

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, pageTitle),
			E('a', {
				'href': L.url('admin/clientmanager/dashboard'),
				'style': 'display:inline-block;margin-bottom:16px;'
			}, _('← 返回客户端列表')),

			E('fieldset', { 'class': 'cbi-section' }, [
				E('legend', {}, _('设备信息')),
				infoTable
			]),

			E('fieldset', { 'class': 'cbi-section' }, [
				E('legend', {}, _('带宽限速')),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, _('下载限速')),
					E('div', { 'class': 'cbi-value-field' }, [dlInput, dlUnitSelect])
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('label', { 'class': 'cbi-value-title' }, _('上传限速')),
					E('div', { 'class': 'cbi-value-field' }, [ulInput, ulUnitSelect])
				]),
				E('div', { 'class': 'cbi-value' }, [
					E('div', { 'class': 'cbi-value-field', 'style': 'text-align:right;' }, [
						applyLimitBtn,
						hasLimit ? removeLimitBtn : ''
					])
				])
			]),

			E('fieldset', { 'class': 'cbi-section' }, [
				E('legend', {}, _('互联网访问控制')),
				E('div', { 'style': 'padding:8px 0' }, blockBtn)
			])
		]);
	},

	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
