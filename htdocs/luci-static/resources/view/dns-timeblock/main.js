'use strict';
'require form';
'require rpc';
'require ui';
'require uci';
'require view';

const ALL_WEEKDAYS = [ '1', '2', '3', '4', '5', '6', '7' ];

const callStatus = rpc.declare({
	object: 'luci.dns-timeblock',
	method: 'status',
});

const callEvents = rpc.declare({
	object: 'luci.dns-timeblock',
	method: 'events',
	params: [ 'limit' ],
});

const callApply = rpc.declare({
	object: 'luci.dns-timeblock',
	method: 'apply',
});

const callSetOverride = rpc.declare({
	object: 'luci.dns-timeblock',
	method: 'set_override',
	params: [ 'section', 'mode' ],
});

function validateTime(sectionId, value) {
	if (!/^(?:[01][0-9]|2[0-3]):[0-5][0-9]$/.test(value || ''))
		return _('Use the 24-hour HH:MM format.');

	return true;
}

function normalizeWeekdays(value) {
	const values = Array.isArray(value)
		? value
		: String(value || '').trim().split(/\s+/);

	return values
		.map(String)
		.filter((weekday, index, weekdays) =>
			ALL_WEEKDAYS.includes(weekday) && weekdays.indexOf(weekday) === index);
}

function normalizeDomain(value) {
	let domain = String(value || '').trim().toLowerCase();
	domain = domain.replace(/^\*\./, '').replace(/\.+$/, '');
	return domain;
}

function validateDomain(sectionId, value) {
	// DynamicList always renders one empty trailing input for adding another
	// item. The option's rmempty setting validates the list itself.
	if (value == null || String(value).trim() === '')
		return true;

	const domain = normalizeDomain(value);
	const labels = domain.split('.');

	if (!domain || domain.length > 253 || labels.length < 2)
		return _('Enter a domain such as example.com or *.example.com.');
	if (/^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$/.test(domain))
		return _('Enter a domain such as example.com or *.example.com.');

	for (const label of labels) {
		if (!/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(label))
			return _('Enter a domain such as example.com or *.example.com.');
	}

	return true;
}

function renderDomainWidget(sectionId, optionIndex, cfgvalue) {
	const widget = form.DynamicList.prototype.renderWidget.call(
		this, sectionId, optionIndex, cfgvalue);
	const input = widget.querySelector('.add-item input[type="text"]');
	const addButton = widget.querySelector('.cbi-button-add');

	if (!input || !addButton)
		return widget;

	const addPendingDomain = function() {
		if (!input.value.trim())
			return;

		// Validate on mobile keyboards which may not emit a useful keyup event.
		input.blur();
		if (validateDomain(sectionId, input.value) !== true) {
			input.focus();
			return;
		}

		input.value = normalizeDomain(input.value);
		addButton.click();
		input.focus();
	};

	// LuCI's DynamicList currently checks only keyCode 13. Some mobile
	// keyboards report key="Enter" with keyCode 0, so their Done/Confirm key
	// otherwise appears to do nothing. Handle both modern key events and the
	// corresponding beforeinput action here.
	input.addEventListener('keydown', function(event) {
		if (event.key === 'Enter' || event.keyCode === 13) {
			event.preventDefault();
			event.stopPropagation();
			addPendingDomain();
		}
	});
	input.addEventListener('beforeinput', function(event) {
		if (event.inputType === 'insertLineBreak' ||
		    event.inputType === 'insertParagraph') {
			event.preventDefault();
			addPendingDomain();
		}
	});

	return widget;
}

function applyRuleOnModalSave(section, viewInstance) {
	const handleModalSave = section.handleModalSave;

	section.handleModalSave = function(modalMap, event) {
		return Promise.resolve(handleModalSave.call(this, modalMap, event))
			.then(() => {
				// LuCI keeps the modal open when validation fails. Only apply
				// after a successful modal save has closed it.
				if (this.getActiveModalMap())
					return;

				return viewInstance.handleSaveApply(event, '0');
			});
	};
}

function statusErrorText(code) {
	const messages = {
		invalid_weekdays: _('Select at least one valid weekday.'),
		invalid_time: _('Use the 24-hour HH:MM format.'),
		equal_time: _('Start and end times must differ; use all-day mode for a full day.'),
		invalid_schedule_type: _('The schedule type is invalid.'),
		invalid_schedule: _('The schedule is invalid.'),
		empty_domains: _('Add at least one domain.'),
		invalid_domain: _('One or more domains are invalid.'),
	};

	return messages[code] || code || '';
}

function rpcErrorText(result) {
	if (typeof(result) === 'number')
		return rpc.getStatusText(result);

	return result?.error || result?.message || _('Unknown error');
}

function runtimeButtonValue(sectionId) {
	return /^new[0-9a-f]+$/i.test(sectionId) ? false : '';
}

return view.extend({
	load: function() {
		return Promise.all([
			callStatus(),
			callEvents(50),
		]);
	},

	getRuleStatus: function(sectionId) {
		const rules = this.runtimeStatus?.rules || [];
		return rules.find((rule) => rule.id === sectionId) || null;
	},

	renderGlobalStatus: function(status) {
		const active = status?.enabled && status?.active_domain_count > 0;
		const health = status?.ok
			? E('span', { 'class': 'label success' }, [ _('Healthy') ])
			: E('span', { 'class': 'label warning' }, [ _('Attention required') ]);
		const state = active
			? E('span', { 'class': 'label notice' }, [ _('Blocking') ])
			: E('span', { 'class': 'label' }, [ status?.enabled ? _('Idle') : _('Disabled') ]);
		const lastApply = status?.last_apply
			? new Date(status.last_apply * 1000).toLocaleString()
			: _('Never');

		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Runtime status') ]),
			E('div', { 'class': 'table' }, [
				E('div', { 'class': 'tr' }, [
					E('div', { 'class': 'td left', 'width': '33%' }, [ _('Health') ]),
					E('div', { 'class': 'td left' }, [ health ]),
				]),
				E('div', { 'class': 'tr' }, [
					E('div', { 'class': 'td left' }, [ _('Current state') ]),
					E('div', { 'class': 'td left' }, [ state ]),
				]),
				E('div', { 'class': 'tr' }, [
					E('div', { 'class': 'td left' }, [ _('Active domains') ]),
					E('div', { 'class': 'td left' }, [ String(status?.active_domain_count || 0) ]),
				]),
				E('div', { 'class': 'tr' }, [
					E('div', { 'class': 'td left' }, [ _('Last applied') ]),
					E('div', { 'class': 'td left' }, [ lastApply ]),
				]),
			]),
			status?.error
				? E('div', { 'class': 'alert-message warning' }, [
					_('Last error: %s').format(status.error),
				])
				: E('div'),
		]);
	},

	renderRuleState: function(sectionId) {
		const status = this.getRuleStatus(sectionId);
		if (!status)
			return E('span', { 'class': 'label' }, [ _('Unknown') ]);

		if (!status.enabled)
			return E('span', { 'class': 'label' }, [ _('Disabled') ]);

		if (!status.valid)
			return E('span', {
				'class': 'label warning',
				'title': statusErrorText(status.error),
			}, [ _('Invalid') ]);

		const label = status.effective_active ? _('Blocking') : _('Allowed');
		const className = status.effective_active ? 'label notice' : 'label success';
		const suffix = status.override !== 'auto'
			? ' · %s'.format(_('Manual'))
			: '';

		return E('span', { 'class': className }, [ label + suffix ]);
	},

	runOverride: function(sectionId, mode) {
		return callSetOverride(sectionId, mode).then((status) => {
			if (!status?.ok) {
				ui.addNotification(null, E('p', {}, [
					_('The operation failed: %s').format(rpcErrorText(status)),
				]), 'error');
				return;
			}

			ui.addNotification(null, E('p', {}, [ _('The runtime state was updated.') ]), 'info');
			window.setTimeout(() => window.location.reload(), 250);
		}).catch((error) => {
			ui.addNotification(null, E('p', {}, [
				_('The operation failed: %s').format(rpcErrorText(error)),
			]), 'error');
		});
	},

	renderEvents: function(eventsResult) {
		const events = eventsResult?.events || [];
		return E('div', { 'class': 'cbi-section' }, [
			E('h3', {}, [ _('Recent events') ]),
			E('pre', {
				'class': 'command-output',
				'style': 'max-height:20em;overflow:auto;white-space:pre-wrap',
			}, [ events.length ? events.join('\n') : _('No events have been recorded yet.') ]),
		]);
	},

	render: function(data) {
		let m, s, o;
		this.runtimeStatus = data[0] || {};

		m = new form.Map('dns-timeblock', _('DNS Time Block'),
			_('Schedule global dnsmasq domain blocking by weekday and time. Rules affect every device that uses this router for DNS.'));

		s = m.section(form.NamedSection, 'global', 'global', _('General settings'));
		s.anonymous = true;
		o = s.option(form.Flag, 'enabled', _('Enable DNS Time Block'));
		o.default = '1';
		o.rmempty = false;

		s = m.section(form.GridSection, 'rule', _('Blocking rules'),
			_('Saving a rule applies it immediately.'));
		s.anonymous = true;
		s.addremove = true;
		s.sortable = true;
		s.nodescriptions = true;
		s.addbtntitle = _('Add blocking rule');
		applyRuleOnModalSave(s, this);

		o = s.option(form.Flag, 'enabled', _('Enabled'));
		o.default = '1';
		o.rmempty = false;
		o.editable = true;

		o = s.option(form.Value, 'name', _('Name'));
		o.rmempty = false;

		o = s.option(form.ListValue, 'schedule_type', _('Schedule'));
		o.value('timed', _('Time range'));
		o.value('all_day', _('All day'));
		o.default = 'timed';
		o.rmempty = false;
		o.editable = true;

		o = s.option(form.MultiValue, 'weekdays', _('Weekdays'));
		o.value('1', _('Monday'));
		o.value('2', _('Tuesday'));
		o.value('3', _('Wednesday'));
		o.value('4', _('Thursday'));
		o.value('5', _('Friday'));
		o.value('6', _('Saturday'));
		o.value('7', _('Sunday'));
		o.default = ALL_WEEKDAYS.slice();
		o.rmempty = false;
		o.modalonly = true;
		// GridSection renders modal-only options in a cloned Map. Read the
		// canonical UCI cache explicitly so the clone sees saved selections.
		// Keep a missing value as null: MultiValue will still render its default,
		// while LuCI's change detection will persist that default on modal save.
		o.cfgvalue = function(sectionId) {
			const value = uci.get('dns-timeblock', sectionId, 'weekdays');
			return value == null ? null : normalizeWeekdays(value);
		};
		o.write = function(sectionId, value) {
			return this.map.data.set(
				this.map.config,
				sectionId,
				this.option,
				normalizeWeekdays(value)
			);
		};
		o.validate = function(sectionId, value) {
			if (!value || (Array.isArray(value) && value.length === 0))
				return _('Select at least one valid weekday.');
			return true;
		};

		o = s.option(form.Value, 'start_time', _('Start time'),
			_('For an overnight range, the early-morning portion belongs to the selected start day.'));
		o.default = '20:00';
		o.rmempty = false;
		o.modalonly = true;
		o.depends('schedule_type', 'timed');
		o.validate = validateTime;

	o = s.option(form.Value, 'end_time', _('End time'));
		o.default = '08:00';
		o.rmempty = false;
		o.modalonly = true;
		o.depends('schedule_type', 'timed');
	o.validate = function(sectionId, value) {
		const result = validateTime(sectionId, value);
		const start = this.map.lookupOption('start_time', sectionId)[0]
			.formvalue(sectionId);

		if (result !== true)
			return result;
		if (start === value)
			return _('Start and end times must differ; use all-day mode for a full day.');
		return true;
	};

		o = s.option(form.DynamicList, 'domain', _('Domains'),
			_('Enter a domain and press Enter or + to add it. A parent domain also blocks all of its subdomains. URLs and IP addresses are not accepted.'));
		o.optional = true;
		o.rmempty = false;
		o.modalonly = true;
		o.validate = validateDomain;
		o.renderWidget = renderDomainWidget;

		o = s.option(form.DummyValue, '_runtime', _('Status'));
		o.rawhtml = true;
		o.cfgvalue = L.bind(function(sectionId) {
			if (/^new[0-9a-f]+$/i.test(sectionId))
				return E('span', {}, [ '—' ]);

			return this.renderRuleState(sectionId);
		}, this);

		o = s.option(form.Button, '_block_now', _('Block now'));
		o.inputstyle = 'apply';
		o.cfgvalue = runtimeButtonValue;
		o.write = function() {};
		o.remove = function() {};
		o.onclick = L.bind(function(ev, sectionId) {
			return this.runOverride(sectionId, 'block');
		}, this);

		o = s.option(form.Button, '_allow_now', _('Allow now'));
		o.inputstyle = 'reset';
		o.cfgvalue = runtimeButtonValue;
		o.write = function() {};
		o.remove = function() {};
		o.onclick = L.bind(function(ev, sectionId) {
			return this.runOverride(sectionId, 'allow');
		}, this);

		o = s.option(form.Button, '_automatic', _('Automatic'));
		o.inputstyle = 'neutral';
		o.cfgvalue = runtimeButtonValue;
		o.write = function() {};
		o.remove = function() {};
		o.onclick = L.bind(function(ev, sectionId) {
			return this.runOverride(sectionId, 'auto');
		}, this);

		return m.render().then((formNode) => E('div', {}, [
			this.renderGlobalStatus(this.runtimeStatus),
			formNode,
			this.renderEvents(data[1]),
			E('div', { 'class': 'cbi-section' }, [
				E('h3', {}, [ _('About') ]),
				E('p', {}, [
					'luci-dns-timeblock by toktc tk · ',
					E('a', {
						'href': 'https://github.com/toktc/luci-dns-timeblock',
						'target': '_blank',
						'rel': 'noreferrer noopener',
					}, [ _('Project homepage') ]),
				]),
			]),
		]));
	},

	handleSaveApply: function(ev, mode) {
		const applied = L.bind(function() {
			document.removeEventListener('uci-applied', applied);
			callApply().then((status) => {
				if (!status?.ok)
					ui.addNotification(null, E('p', {}, [
						_('Configuration was saved, but applying it failed: %s')
							.format(status?.error || _('Unknown error')),
					]), 'error');
			});
		}, this);

		document.addEventListener('uci-applied', applied);
		return this.super('handleSaveApply', [ ev, mode ]);
	},
});
