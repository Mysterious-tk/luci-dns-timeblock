#!/bin/sh

# Copyright 2026 toktc tk
# SPDX-License-Identifier: Apache-2.0

dtb_time_to_minutes() {
	local value="$1" hour minute

	case "$value" in
		[0-2][0-9]:[0-5][0-9]) ;;
		*) return 1 ;;
	esac

	hour="${value%:*}"
	minute="${value#*:}"
	hour="${hour#0}"
	minute="${minute#0}"
	[ -n "$hour" ] || hour=0
	[ -n "$minute" ] || minute=0
	[ "$hour" -le 23 ] || return 1

	printf '%s\n' "$((hour * 60 + minute))"
}

dtb_weekday_selected() {
	local weekday="$1" weekdays="$2"

	case " $weekdays " in
		*" $weekday "*) return 0 ;;
		*) return 1 ;;
	esac
}

dtb_validate_weekdays() {
	local weekdays="$1" weekday count=0

	for weekday in $weekdays; do
		case "$weekday" in
			1|2|3|4|5|6|7) count=$((count + 1)) ;;
			*) return 1 ;;
		esac
	done

	[ "$count" -gt 0 ]
}

dtb_previous_weekday() {
	if [ "$1" -eq 1 ]; then
		printf '7\n'
	else
		printf '%s\n' "$(( $1 - 1 ))"
	fi
}

# Print 1 when active and 0 when inactive. Return non-zero for invalid input.
dtb_schedule_active() {
	local mode="$1" weekdays="$2" start_time="$3" end_time="$4"
	local now_weekday="$5" now_minutes="$6" start_minutes end_minutes previous

	dtb_validate_weekdays "$weekdays" || return 1
	case "$now_weekday" in 1|2|3|4|5|6|7) ;; *) return 1 ;; esac

	if [ "$mode" = "all_day" ]; then
		if dtb_weekday_selected "$now_weekday" "$weekdays"; then
			printf '1\n'
		else
			printf '0\n'
		fi
		return 0
	fi

	[ "$mode" = "timed" ] || return 1
	start_minutes="$(dtb_time_to_minutes "$start_time")" || return 1
	end_minutes="$(dtb_time_to_minutes "$end_time")" || return 1
	[ "$start_minutes" -ne "$end_minutes" ] || return 1

	if [ "$start_minutes" -lt "$end_minutes" ]; then
		if dtb_weekday_selected "$now_weekday" "$weekdays" && \
			[ "$now_minutes" -ge "$start_minutes" ] && \
			[ "$now_minutes" -lt "$end_minutes" ]; then
			printf '1\n'
		else
			printf '0\n'
		fi
		return 0
	fi

	previous="$(dtb_previous_weekday "$now_weekday")"
	if { dtb_weekday_selected "$now_weekday" "$weekdays" && \
		[ "$now_minutes" -ge "$start_minutes" ]; } || \
		{ dtb_weekday_selected "$previous" "$weekdays" && \
		[ "$now_minutes" -lt "$end_minutes" ]; }; then
		printf '1\n'
	else
		printf '0\n'
	fi
}

# A manual override remains valid until the scheduled state changes, or until
# the local date changes for an all-day rule.
dtb_override_active() {
	local mode="$1" created_date="$2" current_date="$3"
	local baseline="$4" scheduled="$5"

	case "$mode" in
		all_day) [ "$created_date" = "$current_date" ] ;;
		timed) [ "$baseline" = "$scheduled" ] ;;
		*) return 1 ;;
	esac
}

# Sort, deduplicate and remove children already covered by a listed parent.
dtb_compact_domains() {
	local input="$1" output="$2"

	awk '
		NF { domains[$0] = 1; order[++count] = $0 }
		END {
			for (i = 1; i <= count; i++) {
				domain = order[i]
				parent = domain
				covered = 0
				while (sub(/^[^.]+\./, "", parent)) {
					if (parent in domains) {
						covered = 1
						break
					}
				}
				if (!covered)
					print domain
			}
		}
	' "$input" | sort -u > "$output"
}

dtb_normalize_domain() {
	local domain label

	domain="$(printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | tr 'A-Z' 'a-z')"
	case "$domain" in \*.*) domain="${domain#*.}" ;; esac
	while :; do
		case "$domain" in
			*.) domain="${domain%.}" ;;
			*) break ;;
		esac
	done

	[ -n "$domain" ] || return 1
	[ "${#domain}" -le 253 ] || return 1
	case "$domain" in
		*[[:space:]]*|*/*|*:*|*\\*|*'='*|*'#'*|*'|'*|*';'*|*'&'*) return 1 ;;
	esac
	printf '%s\n' "$domain" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' && return 1

	printf '%s\n' "$domain" | grep -Eq \
		'^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$' \
		|| return 1

	for label in $(printf '%s' "$domain" | tr '.' ' '); do
		[ "${#label}" -le 63 ] || return 1
	done

	printf '%s\n' "$domain"
}
