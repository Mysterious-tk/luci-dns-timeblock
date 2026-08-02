#!/bin/bash

set -euo pipefail

if [[ $# -ne 4 ]]; then
	echo "usage: $0 <sdk-url> <sha256> <source-dir> <output-dir>" >&2
	exit 2
fi

sdk_url="$1"
sdk_sha256="$2"
source_dir="$3"
output_dir="$4"
archive="${RUNNER_TEMP:-/tmp}/openwrt-sdk-archive"
sdk_dir="${RUNNER_TEMP:-/tmp}/openwrt-sdk"

rm -rf "$sdk_dir" "$output_dir"
mkdir -p "$sdk_dir" "$output_dir"
if ! printf '%s  %s\n' "$sdk_sha256" "$archive" | \
	sha256sum --check --strict >/dev/null 2>&1; then
	curl --fail --location --retry 3 --show-error --output "$archive" "$sdk_url"
fi
printf '%s  %s\n' "$sdk_sha256" "$archive" | sha256sum --check --strict
tar --extract --file "$archive" --directory "$sdk_dir" --strip-components=1

cd "$sdk_dir"
for attempt in 1 2 3; do
	if ./scripts/feeds update -a; then
		break
	fi
	if [[ "$attempt" -eq 3 ]]; then
		echo "failed to update OpenWrt feeds after $attempt attempts" >&2
		exit 1
	fi
	echo "feed update attempt $attempt failed; retrying" >&2
	sleep 5
done
./scripts/feeds install -a
mkdir -p package/luci-dns-timeblock
rsync -a --delete --exclude '.git/' "$source_dir/" package/luci-dns-timeblock/

printf '%s\n' \
	'CONFIG_PACKAGE_luci-app-dns-timeblock=m' \
	'CONFIG_PACKAGE_luci-i18n-dns-timeblock-zh-cn=m' \
	'CONFIG_LUCI_LANG_zh_Hans=y' >> .config
make defconfig
make -j2 package/luci-dns-timeblock/compile V=s

find bin/packages -type f \
	\( -name 'luci-app-dns-timeblock_*.ipk' -o \
	   -name 'luci-i18n-dns-timeblock-zh-cn_*.ipk' \) \
	-exec cp '{}' "$output_dir/" \;

test "$(find "$output_dir" -maxdepth 1 -type f -name '*.ipk' | wc -l)" -eq 2
