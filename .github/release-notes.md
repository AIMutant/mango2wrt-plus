## Install

| Router | How |
|---|---|
| already on TravelWrt | `apk update && apk upgrade` on the router, or **System ➔ Software**; settings stay |
| GL-MG1300 (Mango 2), new | flash `mango2-travelwrt.bin` of the newest [openwrt-mango2 release](https://github.com/AIMutant/openwrt-mango2/releases): OpenWrt with TravelWrt ready to use. Back up first: [1. Backup](https://github.com/AIMutant/travelwrt/blob/main/docs/01-backup.md), [2. Download](https://github.com/AIMutant/travelwrt/blob/main/docs/02-download.md), [3. Flash it](https://github.com/AIMutant/travelwrt/blob/main/docs/03-flash.md) |
| plain openwrt-mango2, or another router on OpenWrt @SERIES@ | the installer: `wget -O /tmp/install.sh https://aimutant.github.io/travelwrt/install.sh && sh /tmp/install.sh` ([way A](https://github.com/AIMutant/travelwrt/blob/main/docs/03-flash.md#way-a-the-installer)) |

The packages are on the feed `https://aimutant.github.io/travelwrt/`, signed with [`mango2wrt-plus.pem`](https://aimutant.github.io/travelwrt/mango2wrt-plus.pem). This release has no files of its own: images come with the releases of openwrt-mango2.

Everything is documented in the [README](https://github.com/AIMutant/travelwrt#readme) and the [docs](https://github.com/AIMutant/travelwrt/blob/main/docs/README.md).
