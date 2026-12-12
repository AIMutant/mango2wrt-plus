# Documentation

How to move a GL.iNet GL-MG1300 (Mango 2) from GL's firmware to this OpenWrt image and keep it running.

| Step | Page |
|---|---|
| 1 | [Back up the old firmware (MTD dump)](01-backup.md) |
| 2 | [Get the new firmware](02-download.md) |
| 3 | [Flash it, update later, go back](03-flash.md) |
| 4 | [Test it (`mg1300-selftest`, `mg1300-hwtest`)](04-test.md) |
| 5 | [FAQ and troubleshooting](05-faq.md) |
| 6 | [Tweaks: Travelmate, WireGuard switch, tethering and more](06-tweaks.md) |

Conventions: commands starting with `$` run on your computer, commands starting with `#` run on the router (SSH as `root`). The router's address is `192.168.1.1` after the first OpenWrt boot; on GL's firmware it is `192.168.8.1`.

Several things below are marked **not verified on hardware**. They follow documentation or analysis, nobody has tried them on a Mango 2 yet. When you try one, please report the result in the matching [issue](../../../issues).

Credits for the device support go to Kovasky Buezo, see the [README](../README.md#credits).
