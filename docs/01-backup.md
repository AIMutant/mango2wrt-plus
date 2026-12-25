# 1. Back up the old firmware

Do this once, before the first flash, while GL's firmware still runs. It takes five minutes and is the only way to get back the radio calibration and MAC addresses of *your* unit if something goes wrong.

## What to save

The Mango 2 has a 2 MB NOR flash with the boot loader and the factory data, and a 128 MB NAND flash with the firmware. The NOR partitions are small and matter most:

| Partition | Content | Size |
|---|---|---|
| `u-boot` | boot loader and its web recovery | 512 KB |
| `u-boot-env` | boot loader settings | 64 KB |
| `factory` | **Wi-Fi calibration data and MAC addresses of your unit** | 64 KB |
| `log`, `CFG` | GL's logs and settings | 256 KB, 128 KB |
| `ubi` | the firmware (NAND) | 128 MB |

The OpenWrt image only writes to `ubi`; it never touches the NOR. The `factory` dump is still the one file you must not lose, because it cannot be recreated. **Do not share it either:** besides the MAC addresses it holds GL's identity of your device, with a certificate and its private key for GL's cloud ([21. GL's firmware](21-stock-firmware-analysis.md)).

## Steps

1. Connect with `ssh root@192.168.8.1`; the password is your GL admin password. If the login is refused, check in GL's admin panel whether SSH is switched on.
2. Check the partition names. They must match the table above; if not, stop and use the numbers your unit shows.

   ```sh
   # cat /proc/mtd
   ```

3. Copy the NOR partitions to your computer. This reads the flash and writes nothing on the router:

   ```sh
   $ mkdir travelwrt-backup && cd travelwrt-backup
   $ for n in 0 1 2 3 4; do ssh root@192.168.8.1 "cat /dev/mtd$n" > mtd$n.bin; done
   $ ssh root@192.168.8.1 cat /proc/mtd > proc-mtd.txt
   $ ls -l
   ```

   Sizes must be exactly 524288 (`mtd0`), 65536 (`mtd1`), 65536 (`mtd2`), 262144 (`mtd3`) and 131072 (`mtd4`) bytes. Copy the folder to a second place you control (a USB stick, another disk of your own) and keep it. Not to a cloud unless encrypted first: `mtd2` holds GL's device certificate and its private key ([21](21-stock-firmware-analysis.md)).

4. Optional: the whole firmware partition (about 128 MB). Useful if you want to restore GL's firmware byte for byte:

   ```sh
   $ ssh root@192.168.8.1 "cat /dev/mtd5" | gzip > mtd5-ubi.bin.gz
   ```

   *Not verified:* reading a NAND partition through `/dev/mtdN` returns the data without the error-correction bytes; restoring such a dump needs `nandwrite` and is not covered here. The official GL image (next point) is the simpler way back.

5. Keep GL's own firmware image for the way back. Download your model's file from [dl.gl-inet.com](https://dl.gl-inet.com/router/travelwrt/stable) and keep it next to the dumps.

6. Optional: GL's own settings backup (**System ➔ Backup**). It is only good for GL's firmware. **Do not restore it onto OpenWrt.** To reuse Wi-Fi names, WireGuard profiles and the like, export them with [`travelwrt-config-export`](13-config-migration.md) instead.

## Checksums

```sh
$ sha256sum *.bin > SHA256SUMS && cat SHA256SUMS
```

Keep `SHA256SUMS` with the files; after a restore you can compare.
