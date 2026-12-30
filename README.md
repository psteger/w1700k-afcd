# AFC for the Gemtek W1700K

Lets hostapd request 6 GHz standard-power (AFC) grants with the router's own
certificate and GPS, on top of a
[`ubi2`](https://github.com/OpenWRT-fanboy/OpenW1700k/tree/ubi2) build.

| Package | Does |
|---|---|
| `wpad-openssl` | `ubi2`'s hostapd, built with `CONFIG_AFC` |
| `afcd` | hostap's AFC daemon, which talks to the AFC server |
| `w1700k-afc` | Supplies the certificate, serial number, FCC ID and location |

**Transmit power does not follow the grant.** Upstream hostapd uses the grant to
choose the channel and to tell clients the limits, but does not pass them to the
driver, and upstream mt76 cannot take them.

## Install on `ubi2`

1. Update to the current [`ubi2` build](https://github.com/w1700k/builds/releases).
2. Copy the three packages from the
   [latest release](https://github.com/smazurov/w1700k-afcd/releases/latest) to
   `/tmp` on the router and install them. Wi-Fi restarts.

   ```sh
   apk update
   apk add --allow-untrusted /tmp/afcd-*.apk /tmp/wpad-openssl-*.apk /tmp/w1700k-afc-*.apk
   ```

3. Turn it on. **From then on, hostapd sends the router's serial number,
   certificate and location to Axon**, at least once a day.

   ```sh
   uci set w1700k-afc.main.enabled=1
   uci commit w1700k-afc
   /etc/init.d/w1700k-afc restart
   logread -e AFC -e w1700k-afc
   ```

The first GPS fix can take a few minutes. If the channel is not granted, hostapd
picks one that is. Without a grant, 6 GHz stays off and hostapd tries again after
3 minutes.

## Update `ubi2` later

Turn AFC off first. The new image's own hostapd rejects the AFC settings, and
6 GHz would stay off.

```sh
uci set w1700k-afc.main.enabled=0
uci commit w1700k-afc
/etc/init.d/w1700k-afc restart
```

Then flash the new image and repeat the steps above.

## Build

`./build.sh` puts the packages in `dist/`. The patch in `hostapd/` is made against
`ubi2`. It turns on `CONFIG_AFC`, packages `afcd` and adds one MediaTek patch that
the build needs.

GPL-2.0-only. hostapd and `afcd` are BSD-3-Clause.
