#!/bin/sh

set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"

for script in \
	"$ROOT/root/usr/lib/dns-timeblock/common.sh" \
	"$ROOT/root/usr/sbin/dns-timeblock" \
	"$ROOT/root/etc/init.d/dns-timeblock" \
	"$ROOT/root/etc/uci-defaults/90-dns-timeblock" \
	"$ROOT/tests/test_common.sh" \
	"$ROOT/tests/test_backend.sh"; do
	sh -n "$script"
done

sh "$ROOT/tests/test_common.sh"
sh "$ROOT/tests/test_backend.sh"

if python3 --version >/dev/null 2>&1; then
	python3 "$ROOT/tests/check_repository.py"
elif python --version >/dev/null 2>&1; then
	python "$ROOT/tests/check_repository.py"
else
	printf '%s\n' 'Python 3 is required for repository checks.' >&2
	exit 1
fi
