#!/usr/bin/env ucode

// Copyright 2026 toktc tk
// SPDX-License-Identifier: Apache-2.0

'use strict';

import { popen } from 'fs';

const backend = '/usr/sbin/dns-timeblock';

function shellquote(value) {
	return "'" + replace(`${value}`, "'", "'\\''") + "'";
}

function commandline(executable, args) {
	let command = shellquote(executable);

	for (let argument in args)
		command += ' ' + shellquote(argument);

	return command;
}

function invoke(args) {
	const process = popen(commandline(backend, args), 'r');

	if (!process)
		return { ok: false, error: 'spawn_failed' };

	const output = process.read('all');
	const status = process.close();

	try {
		const result = json(output || '{}');
		if (status !== 0 && result.ok !== false)
			result.ok = false;
		return result;
	}
	catch (e) {
		return {
			ok: false,
			error: 'invalid_backend_response',
			detail: `${e}`,
		};
	}
}

function read_events(request) {
	let limit = +request?.args?.limit || 50;
	limit = limit < 1 ? 1 : (limit > 200 ? 200 : limit);

	const process = popen("'/sbin/logread' '-e' 'dns-timeblock'", 'r');
	if (!process)
		return { ok: false, error: 'logread_failed', events: [] };

	const output = process.read('all') || '';
	const status = process.close();
	const lines = filter(split(output, /\n/), (line) =>
		length(line) && match(line, /dns-timeblock:/));

	return {
		ok: status === 0,
		events: slice(lines, length(lines) > limit ? length(lines) - limit : 0),
	};
}

function set_override(request) {
	const section = request?.args?.section;
	const mode = request?.args?.mode;

	if (type(section) !== 'string' || !match(section, /^[A-Za-z0-9_]+$/))
		return { ok: false, error: 'invalid_section' };

	if (mode !== 'block' && mode !== 'allow' && mode !== 'auto')
		return { ok: false, error: 'invalid_override' };

	return invoke([ 'override', section, mode, '--json' ]);
}

const methods = {
	status: {
		call: () => invoke([ 'status', '--json' ]),
	},
	events: {
		args: { limit: 50 },
		call: read_events,
	},
	apply: {
		call: () => invoke([ 'apply', '--json' ]),
	},
	set_override: {
		args: { section: '', mode: '' },
		call: set_override,
	},
};

return { 'luci.dns-timeblock': methods };
