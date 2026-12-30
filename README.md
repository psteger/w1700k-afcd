# AFC for the Gemtek W1700K

[openwrt-fanboy's OpenW1700k](https://github.com/openwrt-fanboy/OpenW1700k/tree/ubi2)
(the `ubi2` branch) with AFC added. It asks Axon's AFC server for 6 GHz
standard-power limits, with the router's own certificate and GPS, and transmits
within them.

This is a separate, unofficial build, not made by openwrt-fanboy or OpenWrt.

## What it takes

1. **hostapd** needs `CONFIG_AFC`, which OpenWrt leaves off. That is enough to get a
   grant and follow its channels
   ([`0001`](patches/0001-hostapd-enable-AFC-and-package-afcd.patch)). Upstream
   hostapd does not pass the granted power to the driver, so MediaTek's patches do
   ([`0002`](patches/0002-hostapd-pass-AFC-limits-to-the-driver.patch)).
2. **[`w1700k-afc`](w1700k-afc)** supplies what is specific to the W1700K: its
   certificate, serial number, FCC ID and GPS location. hostap's own `afcd`,
   unmodified, talks to the server.
3. **mt76**, the Wi-Fi driver, needs MediaTek's patches to apply the power limits
   ([`0003`](patches/0003-mt76-apply-AFC-power-limits.patch)). They are adapted to
   `ubi2`. On [`openwrt/mt76`](https://github.com/openwrt/mt76), two of the three
   apply as they are and the one with the limits needs adapting.

Each patch that was changed to fit `ubi2` names its source and the changes.

## Install on `ubi2`

1. Copy the image from the
   [latest release](https://github.com/smazurov/w1700k-afcd/releases/latest) to
   `/tmp` on the router and flash it. Settings are kept. The router is offline for
   a few minutes.

   ```sh
   sysupgrade /tmp/openwrt-airoha-an7581-gemtek_w1700k-ubi-squashfs-sysupgrade.itb
   ```

2. Set the country of the 6 GHz radio to `US`, then turn AFC on. **From then on,
   hostapd sends the router's serial number, certificate and location to Axon**, at
   least once a day.

   ```sh
   uci set w1700k-afc.main.enabled=1
   uci commit w1700k-afc
   /etc/init.d/w1700k-afc restart
   logread -e AFC -e w1700k-afc
   ```

The first GPS fix can take several minutes. If the channel is not granted, hostapd
picks another one.

**Without a grant, 6 GHz stays on at `ubi2`'s normal power**, which can be higher
than a grant allows. hostapd asks again every 3 minutes.

To see the limits in use, in half dBm per channel:

```sh
cat /sys/kernel/debug/ieee80211/phy0/mt76/afc_table
```

The release also has `afcd` and `w1700k-afc` as packages. They are for a later
`ubi2` that already includes the hostapd and driver patches. On `ubi2` without
those patches, use the image.

## Go back to plain `ubi2`

Turn AFC off before you flash. Plain `ubi2`'s hostapd rejects the AFC settings, and
6 GHz would stay off.

```sh
uci set w1700k-afc.main.enabled=0
uci commit w1700k-afc
/etc/init.d/w1700k-afc restart
```

## Build

`./build.sh` builds current `ubi2` with the
[community build's settings](https://github.com/w1700k/builds) and these patches,
and puts the image and packages in `dist/`. It needs OpenWrt's
[build requirements](https://openwrt.org/docs/guide-developer/toolchain/install-buildsystem)
and Go.

GPL-2.0-only. hostapd and its patches are BSD-3-Clause, and the driver patches ISC.
