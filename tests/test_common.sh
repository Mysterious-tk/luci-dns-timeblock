#!/bin/sh

set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
. "$ROOT/root/usr/lib/dns-timeblock/common.sh"

failures=0

assert_equal() {
	expected="$1"
	actual="$2"
	name="$3"
	if [ "$expected" != "$actual" ]; then
		printf 'not ok - %s (expected %s, got %s)\n' "$name" "$expected" "$actual"
		failures=$((failures + 1))
	else
		printf 'ok - %s\n' "$name"
	fi
}

assert_fails() {
	name="$1"
	shift
	if "$@" >/dev/null 2>&1; then
		printf 'not ok - %s (unexpected success)\n' "$name"
		failures=$((failures + 1))
	else
		printf 'ok - %s\n' "$name"
	fi
}

assert_equal 1 "$(dtb_schedule_active timed '1' 20:00 22:00 1 1200)" 'start minute is inclusive'
assert_equal 0 "$(dtb_schedule_active timed '1' 20:00 22:00 1 1320)" 'end minute is exclusive'
assert_equal 0 "$(dtb_schedule_active timed '1' 20:00 08:00 1 420)" 'overnight early part is not same start day'
assert_equal 1 "$(dtb_schedule_active timed '1' 20:00 08:00 2 420)" 'overnight early part belongs to previous start day'
assert_equal 0 "$(dtb_schedule_active timed '1' 20:00 08:00 2 480)" 'overnight end boundary is exclusive'
assert_equal 1 "$(dtb_schedule_active timed '7' 20:00 08:00 1 420)" 'Sunday range continues into Monday'
assert_equal 1 "$(dtb_schedule_active all_day '3' '' '' 3 0)" 'all-day selected weekday'
assert_equal 0 "$(dtb_schedule_active all_day '3' '' '' 4 0)" 'all-day unselected weekday'
assert_fails 'empty weekday list is invalid' dtb_schedule_active timed '' 20:00 21:00 1 1200
assert_fails 'equal timed boundaries are invalid' dtb_schedule_active timed '1' 20:00 20:00 1 1200

assert_equal example.com "$(dtb_normalize_domain '  *.Example.COM.  ')" 'domain normalization'
assert_equal baidu.com "$(dtb_normalize_domain 'baidu.com')" 'common domain is accepted'
assert_equal xn--bcher-kva.example "$(dtb_normalize_domain 'XN--BCHER-KVA.EXAMPLE')" 'punycode domain'
assert_fails 'URL is rejected' dtb_normalize_domain 'https://example.com/path'
assert_fails 'IPv4 is rejected' dtb_normalize_domain '192.168.1.1'
assert_fails 'port is rejected' dtb_normalize_domain 'example.com:53'
assert_fails 'single label is rejected' dtb_normalize_domain 'localhost'
assert_fails 'configuration injection is rejected' dtb_normalize_domain 'example.com/server=1.2.3.4'
assert_fails 'embedded whitespace is rejected' dtb_normalize_domain "example.com
server.example"

assert_fails 'timed override expires on transition' dtb_override_active timed 2026-08-02 2026-08-02 0 1
dtb_override_active timed 2026-08-02 2026-08-02 1 1
assert_fails 'all-day override expires at midnight' dtb_override_active all_day 2026-08-02 2026-08-03 1 1
dtb_override_active all_day 2026-08-02 2026-08-02 1 0

tmp_dir="${TMPDIR:-/tmp}/dns-timeblock-tests.$$"
mkdir -p "$tmp_dir"
trap 'rm -rf "$tmp_dir"' EXIT INT TERM
printf '%s\n' child.example.com example.com example.com other.example.net > "$tmp_dir/input"
dtb_compact_domains "$tmp_dir/input" "$tmp_dir/output"
assert_equal "example.com
other.example.net" "$(cat "$tmp_dir/output")" 'parent domains cover children and duplicates'

[ "$failures" -eq 0 ] || exit 1
