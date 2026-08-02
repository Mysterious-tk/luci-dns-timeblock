#!/bin/sh

set -eu

ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT INT TERM

mkdir -p "$TMP_ROOT/lib" "$TMP_ROOT/bin" "$TMP_ROOT/runtime" \
	"$TMP_ROOT/dns1" "$TMP_ROOT/dns2"

cat > "$TMP_ROOT/lib/functions.sh" <<'EOF'
config_load() {
	case "$1" in
		dns-timeblock) CONFIG_ACTIVE_SECTIONS="$DTB_SECTIONS" ;;
		dhcp) CONFIG_ACTIVE_SECTIONS="$DHCP_SECTIONS" ;;
		*) return 1 ;;
	esac
}

config_get() {
	local destination="$1" section="$2" option="$3" default="${4:-}" result
	eval "result=\${${section}_${option}-$default}"
	eval "$destination=\"\$result\""
}

config_get_bool() {
	local destination="$1" section="$2" option="$3" default="${4:-0}" bool_value
	config_get bool_value "$section" "$option" "$default"
	case "$bool_value" in 1|on|true|yes|enabled) bool_value=1 ;; *) bool_value=0 ;; esac
	eval "$destination=\"\$bool_value\""
}

config_foreach() {
	local callback="$1" wanted_type="$2" section actual_type
	for section in $CONFIG_ACTIVE_SECTIONS; do
		eval "actual_type=\${${section}_TYPE-}"
		[ "$actual_type" = "$wanted_type" ] || continue
		"$callback" "$section"
	done
}

config_list_foreach() {
	local section="$1" option="$2" callback="$3" values value
	eval "values=\${${section}_${option}-}"
	for value in $values; do
		"$callback" "$value"
	done
}
EOF

: > "$TMP_ROOT/lib/jshn.sh"

cat > "$TMP_ROOT/bin/dnsmasq" <<'EOF'
#!/bin/sh
[ "${DNS_TEST_SYNTAX_FAIL:-0}" -eq 0 ]
EOF

cat > "$TMP_ROOT/bin/dnsmasq-init" <<'EOF'
#!/bin/sh
count=0
[ ! -f "$DNS_TEST_RELOAD_COUNT" ] || count="$(cat "$DNS_TEST_RELOAD_COUNT")"
printf '%s\n' "$((count + 1))" > "$DNS_TEST_RELOAD_COUNT"
[ "${DNS_TEST_RELOAD_FAIL:-0}" -eq 0 ]
EOF

cat > "$TMP_ROOT/bin/logger" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$DNS_TEST_LOG"
EOF
chmod +x "$TMP_ROOT/bin/dnsmasq" "$TMP_ROOT/bin/dnsmasq-init" "$TMP_ROOT/bin/logger"

export DNS_TIMEBLOCK_FUNCTIONS_LIB="$TMP_ROOT/lib/functions.sh"
export DNS_TIMEBLOCK_JSHN_LIB="$TMP_ROOT/lib/jshn.sh"
export DNS_TIMEBLOCK_COMMON_LIB="$ROOT/root/usr/lib/dns-timeblock/common.sh"
export DNS_TIMEBLOCK_RUNTIME_DIR="$TMP_ROOT/runtime"
export DNS_TIMEBLOCK_DNSMASQ_BIN="$TMP_ROOT/bin/dnsmasq"
export DNS_TIMEBLOCK_DNSMASQ_INIT="$TMP_ROOT/bin/dnsmasq-init"
export DNS_TIMEBLOCK_DNSMASQ_PROCESS=
export DNS_TEST_RELOAD_COUNT="$TMP_ROOT/reloads"
export DNS_TEST_LOG="$TMP_ROOT/events.log"
export PATH="$TMP_ROOT/bin:$PATH"
export DNS_TIMEBLOCK_NOW_DATE=2026-08-03
export DNS_TIMEBLOCK_NOW_WEEKDAY=1
export DNS_TIMEBLOCK_NOW_TIME=20:00

export DTB_SECTIONS='global rule1'
export global_TYPE=global global_enabled=1
export rule1_TYPE=rule rule1_name=Test rule1_enabled=1
export rule1_schedule_type=timed rule1_weekdays='1'
export rule1_start_time=20:00 rule1_end_time=22:00
export rule1_domain='example.com child.example.com'
export DHCP_SECTIONS='dns1 dns2'
export dns1_TYPE=dnsmasq dns1_disabled=0 dns1_confdir="$TMP_ROOT/dns1"
export dns2_TYPE=dnsmasq dns2_disabled=0 dns2_confdir="$TMP_ROOT/dns2"

BACKEND="$ROOT/root/usr/sbin/dns-timeblock"

assert_equal() {
	expected="$1"
	actual="$2"
	name="$3"
	if [ "$expected" != "$actual" ]; then
		printf 'not ok - %s (expected %s, got %s)\n' "$name" "$expected" "$actual"
		exit 1
	fi
	printf 'ok - %s\n' "$name"
}

assert_file_contains() {
	file="$1"
	text="$2"
	name="$3"
	grep -Fqx "$text" "$file" || {
		printf 'not ok - %s\n' "$name"
		exit 1
	}
	printf 'ok - %s\n' "$name"
}

sh "$BACKEND" apply
assert_file_contains "$TMP_ROOT/dns1/dns-timeblock.conf" 'address=/example.com/' 'first dnsmasq instance receives NXDOMAIN rule'
assert_file_contains "$TMP_ROOT/dns2/dns-timeblock.conf" 'address=/example.com/' 'second dnsmasq instance receives NXDOMAIN rule'
assert_equal 1 "$(grep -c '^address=' "$TMP_ROOT/dns1/dns-timeblock.conf")" 'covered child domain is omitted'
assert_equal 1 "$(cat "$DNS_TEST_RELOAD_COUNT")" 'initial change reloads once'

sh "$BACKEND" apply
assert_equal 1 "$(cat "$DNS_TEST_RELOAD_COUNT")" 'unchanged configuration does not reload'

sh "$BACKEND" override rule1 allow
assert_equal 2 "$(cat "$DNS_TEST_RELOAD_COUNT")" 'manual allow removes blocking and reloads once'
[ ! -f "$TMP_ROOT/dns1/dns-timeblock.conf" ]
sh "$BACKEND" apply
assert_equal 2 "$(cat "$DNS_TEST_RELOAD_COUNT")" 'manual allow remains until the timed transition'

export DNS_TIMEBLOCK_NOW_TIME=22:00
sh "$BACKEND" apply
[ ! -s "$TMP_ROOT/runtime/overrides" ]
printf '%s\n' 'ok - timed override expires at the next schedule transition'

export DNS_TIMEBLOCK_NOW_TIME=20:00
sh "$BACKEND" apply
assert_equal 3 "$(cat "$DNS_TEST_RELOAD_COUNT")" 'automatic schedule resumes blocking'
cp "$TMP_ROOT/dns1/dns-timeblock.conf" "$TMP_ROOT/before-failure"

export rule1_domain='changed.example.com'
export DNS_TEST_RELOAD_FAIL=1
if sh "$BACKEND" apply; then
	printf '%s\n' 'not ok - reload failure should fail apply'
	exit 1
fi
cmp -s "$TMP_ROOT/before-failure" "$TMP_ROOT/dns1/dns-timeblock.conf"
printf '%s\n' 'ok - reload failure restores the previous configuration'
unset DNS_TEST_RELOAD_FAIL

export DNS_TEST_SYNTAX_FAIL=1
if sh "$BACKEND" apply; then
	printf '%s\n' 'not ok - syntax failure should fail apply'
	exit 1
fi
cmp -s "$TMP_ROOT/before-failure" "$TMP_ROOT/dns1/dns-timeblock.conf"
printf '%s\n' 'ok - syntax failure preserves the previous configuration'
unset DNS_TEST_SYNTAX_FAIL

export rule1_domain='example.com'
export global_enabled=0
sh "$BACKEND" apply
[ ! -f "$TMP_ROOT/dns1/dns-timeblock.conf" ]
printf '%s\n' 'ok - global disable clears managed configuration'

mkdir -p "$TMP_ROOT/runtime/lock"
printf '%s\n' 999999 > "$TMP_ROOT/runtime/lock/pid"
sh "$BACKEND" apply
printf '%s\n' 'ok - stale lock is recovered'

export global_enabled=1
export DTB_SECTIONS='global rule1'
sh "$BACKEND" override rule1 allow
[ -s "$TMP_ROOT/runtime/overrides" ]
export DTB_SECTIONS='global'
sh "$BACKEND" apply
[ ! -s "$TMP_ROOT/runtime/overrides" ]
printf '%s\n' 'ok - overrides for removed rules are pruned'
