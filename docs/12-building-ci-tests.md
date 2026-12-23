# 12. Building, CI, tests

## Building

`build.sh` builds no OpenWrt and no image: it takes OpenWrt's **SDK** of the release in `OPENWRT_REF` (from downloads.openwrt.org, checked against its `sha256sums`) and builds the packages of `packages/` with it ([layout](11-hardware-and-layout.md#layout)), which takes minutes. The images are made by [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2) from these packages on the feed (`mango2/travelwrt.sh` there). `build.sh` needs Linux and the prerequisites of the OpenWrt SDK (the package list is in `.github/workflows/build.yml`), and runs as a normal user:

```sh
./build.sh
```

The packages land with their signed index in `work/out/feed/`. Without `APK_KEY` (a file with the feed's private key) the SDK signs with a key of its own; routers that trust only `mango2wrt-plus.pem` then refuse those packages, which is fine for a test. On macOS the same runs in Docker:

```sh
docker build -t openwrt-builder docker/
docker run --rm -v openwrt-build:/build -v "$PWD":/src:ro openwrt-builder
```

`configs/packages.txt`, `configs/modules.txt` and the keys in `configs/keys/` are read by openwrt-mango2 when it makes the TravelWrt image: what goes into it, which kernel modules must be installable, and the key of OpenWrt's feeds (`openwrt-25.12.pem`, from OpenWrt's keyring). A new OpenWrt series needs its key there.

## CI & Releases (GitHub Actions)

GitHub Actions builds the packages on GitHub-hosted runners (`.github/workflows/build.yml`), with `build.sh` as above, so no own build server is needed:

- **Test build:** start the *Build* workflow by hand without `release_tag`, on any branch (Actions ➔ Build ➔ Run workflow, or `gh workflow run build.yml --ref BRANCH`). It builds that branch and keeps the packages as a workflow artifact (`travelwrt-packages`), downloadable from the run page for 90 days. Pushes and merges start no build of their own: a release no longer waits behind one ([#94](../../../issues/94)). Pull requests run the tests (`test.yml`), not the build.
- **Tag build:** a tag like `v25.12.7-mg1300.1` builds with OpenWrt's SDK of `v25.12.7` (the part before `-mg1300`) and publishes a GitHub release: its notes, **no files** (the packages are on the feed, the images at openwrt-mango2). The number after `-mg1300.` counts releases against the same OpenWrt release. After publishing, the step *Put the packages on the feed* copies the packages and their index, signed with the secret `APK_PRIVATE_KEY` (its public part is `rootfs/etc/apk/keys/mango2wrt-plus.pem`; a release without it stops), to the branch `gh-pages`, folder `<series>/` (for example `25.12/`): GitHub Pages serves it as the feed of [apk upgrade](07-packages.md#the-packages-of-this-image-and-apk-upgrade), and `scripts/pages-index.sh` writes its [start page](https://aimutant.github.io/travelwrt/). Kernel modules are on the feed of openwrt-mango2. The release text is written at every build by `scripts/release-notes.sh`: a header (release candidates are marked as pre-release), for a release candidate **Changes since the previous release** (one line per merged pull request, its title and number, plus a link to the full diff), for a final release the **features** (the table in the README), the **breaking changes** and changes from its section of `CHANGELOG.md`, and every pull request since the final release before as *#number: title*, and how to install it, from `.github/release-notes.md` (`@TAG@`, `@OPENWRT_REF@` and `@SERIES@` are replaced). So give every pull request a title that reads well as a change note, and keep the template free of statements that go out of date; the status lives in the README. The checkout fetches the full history for this. A final release therefore needs a section `## <tag>` in `CHANGELOG.md` with `### Breaking changes` (`- None known.` if there are none) before it is built. After a final release `scripts/prune-rcs.sh` removes the releases of old release candidates: kept are all final releases and the candidates of this release and of the final release before it (releasing `.4` keeps those of `.3`, removes those of `.2` and older); the git tags stay. Without `--delete` the script only lists them. Edit the text of a published release by hand only to add test results.

  ```sh
  git tag v25.12.7-mg1300.1
  git push origin v25.12.7-mg1300.1
  ```

- **Newer OpenWrt first** ([#102](../../../issues/102)): before the build, `scripts/upstream-check.sh` compares the OpenWrt release the build uses with the newest final release of the same series (25.12.x; release candidates do not count). A release build stops when a newer one is out: release openwrt-mango2 on it and update `OPENWRT_REF` in `build.sh` first, or start the run with `allow_older_openwrt` for a fix on the old base. A test build only warns. A new series (for example 26.03) is only reported. The workflow *OpenWrt releases* (`upstream.yml`) runs the same check once a day and opens an issue per new version, so the update is planned before anyone starts a build.
- **Release without pushing a tag:** start the *Build* workflow by hand (Actions ➔ Build ➔ Run workflow, or `gh workflow run build.yml --ref main -f release_tag=v25.12.7-mg1300.1`). With `release_tag` set it checks that neither the tag nor a release exists (before the long build), builds `main`, creates the release as a **draft** and then publishes it, which creates the tag on the built commit; that tag starts no second build. `prerelease` (default on) marks it as a pre-release. A published release is never replaced; a draft left over from a failed run is.
- **Release candidates:** a tag may end in `-rcN`, e.g. `v25.12.7-mg1300.1-rc1`. It builds like any other tag, is always published as a **pre-release**, and so never becomes "latest": the online upgrade does not offer it. Use `-rc1`, `-rc2`, ... for test builds of an upcoming `-mg1300.N`, and tag the final build without the suffix.

- **No release starts on its own:** a new OpenWrt release only opens an issue (*OpenWrt releases*, above). A release of openwrt-mango2 on the new OpenWrt release comes first, then `OPENWRT_REF` here, and a release candidate; the nightly job that tagged and built a release by itself is gone ([#137](../../../issues/137)).

How the runner is set up:

- `ubuntu-24.04` with the prerequisites of the SDK installed through `apt`; no builder container. `build.sh` runs as the runner user, its work folder in `$RUNNER_TEMP`.
- No caches any more: the SDK comes ready-made, a build takes about two minutes, one of it the build step (it was about 50 minutes with the whole OpenWrt build, [#94](../../../issues/94)). The SDK only gets the feed of `packages/`: with OpenWrt's feeds it would build every package ours depend on first. For the same reason no package depends on a kernel module directly (the SDK would go through the kernel package, five minutes each time); `wireguard-tools` brings `kmod-wireguard`.
- **Queues:** releases (tags and runs with `release_tag`) run one after the other in one group; test builds in a group per branch. A group keeps only one waiting run, so a test build can never push a waiting release out of the queue.
- Builds run one at a time (`concurrency`), and the workflows only need the built-in `GITHUB_TOKEN` (`contents: write` for the build, `issues: write` for the check for new OpenWrt releases).

### This repository is public

What that means for builds and downloads:

- **Downloads need no login.** Release assets (of openwrt-mango2) and the feed can be fetched by anyone, also by the router (online upgrade, [in-firmware upgrades](10-online-upgrade.md)). Workflow artifacts still need a GitHub login.
- **Build minutes are free.** Hosted runners cost nothing for public repositories. A build of openwrt-mango2 itself takes about 50 minutes (test build, image only) to two hours (a release with every kernel module, ImageBuilder, SDK and the TravelWrt image), so avoid re-running failed builds blindly.
- **Artifacts expire.** Workflow artifacts are kept for 90 days by default; releases stay until deleted.
- **Only the owner can push.** `main` is protected (pull request and the `test` check required, no force push), release tags `v*` cannot be moved or deleted, and workflows from outside contributors need approval before they run.

The builder image (`docker/Dockerfile`) runs `build.sh` on a computer without the SDK's prerequisites, for example on macOS (see [Building](#building)). The Gitea workflow of the original project is gone: it built an image, which is made by openwrt-mango2 now.

## Tests

```sh
sh tests/run.sh             # every tests/*.sh, found by name
sh scripts/shellcheck.sh    # shellcheck 0.11 over every shell script, warnings fail
```

`tests/run.sh` runs every script in `tests/`: for example `static.sh` (shell and JavaScript syntax, executable bits, pinned actions, package and keep lists), `switch.sh` (switch logic against stand-ins), `gl-upgrade.sh`, `sniffer.sh`, and `commands.sh`, which stops scripts in the image from calling commands that BusyBox on the router lacks (`paste` once emptied the Wi-Fi scan on the device while every test on the PC passed). `.shellcheckrc` sets the BusyBox dialect. The `test` workflow runs both, with a pinned shellcheck binary, on every pull request and takes about three minutes. The package build runs only by hand and for releases, so pull requests cost almost no Actions minutes. Merge only after `test` is green.

## Screenshots

The pictures in `docs/images/screens` and `docs/images/tour.gif` ([20. Every page explained](20-screens.md)) are taken by a script, not on a router:

```sh
$ sh scripts/screenshots/run.sh                       # all of shots.json into docs/images/screens
$ sh scripts/screenshots/run.sh /tmp/shots uplink vpn # some of them, somewhere else
```

While it takes the pictures it checks the button rule of [16](16-control-room-theme.md) ([#231](../../../issues/231)): a card of these pages with two main buttons is named and the run ends with exit code 3.

- `run.sh` fetches LuCI at the commit of the image (`LUCI_COMMIT`) and the update page of openwrt-mango2 into `~/.cache/mango2wrt-screenshots`, starts `server.js`, and takes the shots with headless Chromium (`shoot.js`, over the DevTools protocol, no npm packages). Needs node 20 or later, `chromium`, `curl`, and `python3-pil` to shrink the pictures and make the tour.
- `server.js` serves the real pages: LuCI's files with this repository's `rootfs/www` on top, the menu of a router (`menu.json`), and a page frame like the theme's header and footer. Instead of the router's `ubus` it answers from `mock.js`: **made-up data only**, documentation addresses (`192.0.2.x`, `198.51.100.x`, `203.0.113.x`, `10.20.30.x`, `2001:db8::`), names like *Hotel Example*, `corp.example`, `vpn.example.net`, MAC addresses `02:00:00:00:00:xx`. A call it does not know is listed at the end (`unmocked`), as is a file it cannot find (`missing`).
- `shots.json`: one entry per picture, with the page, theme (`dark`, `light`, `mono`), view (`easy`, `advanced`), size, a script to run first (open a scan) and the numbered marks of [20](20-screens.md); a mark names an element by CSS or by its text (`"text:Saved networks"`). A shot with marks gives `<id>.png` and `<id>-marked.png`.
- `tour.py` makes `docs/images/tour.gif` of the README from them: every page of the menu TravelWrt in the wide format, each with a caption bar in the theme's colours (what the page does for you); the captions are in its list `PAGES`. A new page in the menu TravelWrt gets a line there.
- After a change to a page: take its picture again and check the numbers on [20](20-screens.md). `tests/screenshots.sh` makes sure that the stand-in data stays made up and that every picture the docs show exists.

## Staying in sync with the original

This repository started as a copy of [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300) by Kovasky Buezo. Since the split, the device support (device tree, image definition, mt76 patches, board.json backport) lives in [openwrt-mango2](https://github.com/AIMutant/openwrt-mango2), and that is where changes of the original are taken over; this repository has no OpenWrt tree left to merge into. Also look there for a newer OpenWrt release and whether GL.iNet's own MG1300 support has been merged into OpenWrt. Here, `OPENWRT_REF` in `build.sh` follows it. Keep `LICENSE` (GPL-2.0) and the credits in the README.

## Wiki

The pages in `docs/` are the source. A GitHub wiki is a separate git repository (`<repo>.wiki.git`), so the wiki is a copy that is made on demand:

```sh
git clone https://github.com/AIMutant/travelwrt.wiki.git /tmp/wiki   # after enabling the wiki and creating its first page in the web UI
python3 scripts/docs-to-wiki.py /tmp/wiki
cd /tmp/wiki && git add -A && git commit -m "Sync from docs/" && git push
```

`scripts/docs-to-wiki.py` renames `docs/README.md` to `Home`, writes a `_Sidebar.md`, turns links between pages into wiki links and links to files, the README and issues into absolute GitHub URLs. Edit `docs/`, not the wiki; the next sync overwrites it.

