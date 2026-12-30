#!/bin/sh
# Builds the packages into dist/. Everything reusable is kept in build/.
set -eu

target=https://downloads.openwrt.org/snapshots/targets/airoha/an7581
ubi2=https://github.com/OpenWRT-fanboy/OpenW1700k
hostapd=package/network/services/hostapd
packages="wpad-openssl afcd w1700k-afc"

repo=$(cd "$(dirname "$0")" && pwd)
sdk=$repo/build/sdk
shared=$repo/build/shared

fetch_sdk() {
	entry=$(curl -fsSL "$target/sha256sums" | grep ' \*openwrt-sdk-.*\.tar\.zst$')
	archive=$repo/build/sdk.tar.zst
	curl -fL --retry 3 -o "$archive" "$target/${entry#* \*}"
	echo "${entry%% *}  $archive" | sha256sum -c -
	rm -rf "$sdk.new"
	mkdir "$sdk.new"
	tar --zstd -xf "$archive" -C "$sdk.new" --strip-components=1
	rm "$archive"
	mv "$sdk.new" "$sdk"
}

prepare_feeds() {
	sed -n \
		-e 's,https://git.openwrt.org/feed/,https://github.com/openwrt/,' \
		-e 's,https://git.openwrt.org/openwrt/,https://github.com/openwrt/,' \
		-e '/^src-git .*base /p' -e '/^src-git packages /p' \
		feeds.conf.default > feeds.conf
	echo "src-link w1700k_afc $repo" >> feeds.conf
	# The SDK would otherwise compile every kernel module it was built with.
	sed -i 's/^\tdefault m$/\tdefault n/' Config-build.in
	./scripts/feeds update base packages
	# Nothing here links curl's GnuTLS variant, and its dependencies take most of a clean build.
	sed -i '/BuildPackage,libcurl-gnutls/d' feeds/packages/net/curl/Makefile
	./scripts/feeds update -i packages

	git clone -q --depth 1 --filter=blob:none --sparse -b ubi2 "$ubi2" ubi2
	git -C ubi2 sparse-checkout set "$hostapd"
}

patch_hostapd() {
	applied=$(cat "$repo"/hostapd/*.patch | sha256sum)
	[ "$applied" != "$(cat ubi2/.applied 2>/dev/null)" ] || return 0
	git -C ubi2 checkout -q -- .
	git -C ubi2 clean -fdq "$hostapd"
	for patch in "$repo"/hostapd/*.patch; do
		git -C ubi2 apply "$patch"
	done
	rm -rf feeds/base/network/services/hostapd
	cp -a "ubi2/$hostapd" feeds/base/network/services/hostapd
	./scripts/feeds update -i base
	echo "$applied" > ubi2/.applied
}

mkdir -p "$shared/dl" "$shared/ccache" "$repo/dist"
[ -d "$sdk" ] || fetch_sdk
cd "$sdk"
[ -e ubi2/.git ] || prepare_feeds
patch_hostapd
./scripts/feeds update w1700k_afc
# shellcheck disable=SC2086
./scripts/feeds install $packages

# The Wi-Fi driver is only selected because it turns on hostapd's Wi-Fi 6 and 7 support.
cat > .config <<EOF
# CONFIG_ALL_NONSHARED is not set
# CONFIG_ALL_KMODS is not set
# CONFIG_ALL is not set
CONFIG_DEVEL=y
CONFIG_AUTOREMOVE=y
CONFIG_CCACHE=y
CONFIG_CCACHE_DIR="$shared/ccache"
CONFIG_DOWNLOAD_FOLDER="$shared/dl"
CONFIG_PACKAGE_kmod-mt7996e=m
EOF
for package in $packages; do
	echo "CONFIG_PACKAGE_$package=m" >> .config
done
make defconfig
make package/hostapd/compile package/w1700k-afc/compile -j"$(nproc)" "$@"

rm -f "$repo"/dist/*.apk
for package in $packages; do
	find bin -name "$package-[0-9]*.apk" -exec cp {} "$repo/dist/" \;
done
ls -l "$repo/dist"
