#!/bin/sh
# Builds the image and packages into dist/. Everything reusable is kept in build/.
set -eu

ubi2=https://github.com/openwrt-fanboy/OpenW1700k
builds=https://github.com/w1700k/builds
published=https://w1700k.github.io/builds

repo=$(cd "$(dirname "$0")" && pwd)
tree=$repo/build/ubi2
settings=$repo/build/builds
shared=$repo/build/shared
jobs=${JOBS:-$(nproc)}

checkout() {
	[ -d "$3/.git" ] || git clone -q --depth 1 -b "$2" "$1" "$3"
	git -C "$3" fetch -q --depth 1 origin "$2"
	git -C "$3" reset -q --hard FETCH_HEAD
	git -C "$3" clean -fdq
}

mkdir -p "$shared/dl" "$shared/ccache" "$repo/dist"
checkout "$builds" main "$settings"
checkout "$ubi2" ubi2 "$tree"
cd "$tree"

for patch in "$repo"/patches/*.patch; do
	git apply --whitespace=nowarn "$patch"
done
cp -R "$repo/w1700k-afc" package/

for feed in feeds/*/.git; do
	[ -e "$feed" ] || continue
	git -C "${feed%/.git}" reset -q --hard
	git -C "${feed%/.git}" clean -fdq
done
./scripts/feeds update -a
./scripts/feeds install -a

rm -rf files
cp -R "$settings/user/default/files" files
curl -fsSL --create-dirs -o files/etc/apk/repositories.d/distfeeds.list "$published/distfeeds.list"
curl -fsSL -o files/etc/vermagic.txt "$published/vermagic.txt"
bash "$settings/user/default/custom.sh"
mkdir -p files/etc/config
sed "s/option enabled '0'/option enabled '1'/" "$repo/w1700k-afc/files/w1700k-afc.config" > files/etc/config/w1700k-afc

cp "$settings/user/ubi2/config.diff" .config
cat >> .config <<CONFIG
CONFIG_PACKAGE_afcd=y
CONFIG_PACKAGE_w1700k-afc=y
CONFIG_CCACHE_DIR="$shared/ccache"
CONFIG_DOWNLOAD_FOLDER="$shared/dl"
CONFIG
make defconfig
for package in wpad-openssl afcd w1700k-afc; do
	grep -qx "CONFIG_PACKAGE_$package=y" .config || { echo "$package is not in the image" >&2; exit 1; }
done

make -j"$jobs" download
make -j"$jobs" "$@"
rm -f "$repo"/dist/*
cp bin/targets/airoha/an7581/*gemtek_w1700k-ubi-squashfs-sysupgrade.itb \
	bin/packages/*/*/afcd-[0-9]*.apk bin/packages/*/*/w1700k-afc-[0-9]*.apk "$repo/dist/"
