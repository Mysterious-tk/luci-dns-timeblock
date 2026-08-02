#!/bin/bash

set -euo pipefail

if [[ $# -lt 1 ]]; then
	echo "usage: $0 <ipk>..." >&2
	exit 2
fi

for ipk in "$@"; do
	ipk="$(realpath "$ipk")"
	work="$(mktemp -d)"
	trap 'rm -rf "$work"' EXIT
	(
		cd "$work"
		if ar t "$ipk" >/dev/null 2>&1; then
			ar x "$ipk"
		elif gzip -t "$ipk" >/dev/null 2>&1 && tar -tzf "$ipk" >/dev/null 2>&1; then
			tar -xzf "$ipk"
		elif tar -tf "$ipk" >/dev/null 2>&1; then
			tar -xf "$ipk"
		else
			echo "unsupported IPK container: $ipk" >&2
			exit 1
		fi
		control_archive="$(find . -maxdepth 1 -type f -name 'control.tar.*' -print -quit)"
		case "$control_archive" in
			*.gz) tar -xzf "$control_archive" ;;
			*.xz) tar -xJf "$control_archive" ;;
			*.zst) tar --zstd -xf "$control_archive" ;;
			*) echo "unsupported control archive in $ipk" >&2; exit 1 ;;
		esac
		grep -qx 'Architecture: all' control
	)
	rm -rf "$work"
	trap - EXIT
done
