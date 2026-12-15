# Building, CI, tests and staying in sync

## Building

The OpenWrt build system needs Linux on a case-sensitive filesystem, so on macOS it runs in Docker with the build tree in a named volume:

```sh
docker build -t openwrt-builder docker/
docker run --rm -v openwrt-build:/build -v "$PWD":/src:ro openwrt-builder
```

The first build compiles the whole toolchain and takes a while; later builds reuse it from the volume. Images land in `/build/openwrt/bin/targets/ramips/mt7621/` inside the volume.

On a Linux host with the OpenWrt build prerequisites installed (see the package list in `.github/workflows/build.yml`), `build.sh` also runs directly, as a normal user:

```sh
./build.sh -j"$(nproc)"
```


## CI & Releases (GitHub Actions)

GitHub Actions builds the images on GitHub-hosted runners (`.github/workflows/build.yml`), so no own build server is needed:

- **Test build:** start the *Build* workflow by hand without `release_tag`, on any branch (Actions ➔ Build ➔ Run workflow, or `gh workflow run build.yml --ref BRANCH`). It builds that branch and keeps the images as a workflow artifact (`openwrt-gl-mg1300`), downloadable from the run page for 90 days. Pushes and merges start no build of their own: a release no longer waits behind one ([#94](../../../issues/94)). Pull requests run the tests (`test.yml`), not the build.
- **Manual build:** **Actions ➔ Build ➔ Run workflow** builds the selected branch the same way.
- **Tag build:** a tag like `v25.12.6-mg1300.2` builds against upstream OpenWrt `v25.12.6` (the part before `-mg1300`), computes SHA256 checksums and publishes a GitHub release with the sysupgrade and initramfs images and `sha256sums`. The number after `-mg1300.` counts builds against the same OpenWrt release. Every release also carries `kmods-<tag>.tar.gz` (the kernel modules and packages built with the image's own kernel, plus the build's public apk key; the modules of the official feed do not fit this kernel) and `build-info-<tag>.tar.gz` (OpenWrt and feed commits, the configuration diff, patch checksums, package lists, the file list of `rootfs/`). Both are made by `scripts/release-assets.sh` before the checksums, so the signed `sha256sums` covers them. The release text is written at every build by `scripts/release-notes.sh`: a header (release candidates are marked as pre-release), **Changes since the previous release** (one line per merged pull request, its title and number, taken from the history between the previous tag and the build, plus a link to the full diff), the how-to from `.github/release-notes.md` (`@TAG@` and `@OPENWRT_REF@` are replaced) and a table of the files that are really attached. So give every pull request a title that reads well as a change note, and keep the template free of statements that go out of date; the status lives in the README. The checkout fetches the full history for this. Edit the text of a published release by hand only to add test results.

  ```sh
  git tag v25.12.6-mg1300.2
  git push origin v25.12.6-mg1300.2
  ```

- **Newer OpenWrt first** ([#102](../../../issues/102)): before the long build, `scripts/upstream-check.sh` compares the OpenWrt release the build uses with the newest final release of the same series (25.12.x; release candidates do not count). A release build stops when a newer one is out: update `OPENWRT_REF` in `build.sh` first, or start the run with `allow_older_openwrt` for a fix on the old base. A test build only warns. A new series (for example 26.03) is only reported. The workflow *OpenWrt releases* (`upstream.yml`) runs the same check once a day and opens an issue per new version, so the update is planned before anyone starts a build.
- **Release without pushing a tag:** start the *Build* workflow by hand (Actions ➔ Build ➔ Run workflow, or `gh workflow run build.yml --ref main -f release_tag=v25.12.6-mg1300.2`). With `release_tag` set it checks that neither the tag nor a release exists (before the long build), builds `main`, creates the release as a **draft**, checks that every built file is attached, and only then publishes it, which creates the tag on the built commit. `prerelease` (default on) marks it as a pre-release. A published release is never replaced; a draft left over from a failed run is. GitHub normally does not start workflows for tags created with the workflow's own token, so no second build should start (to be confirmed by the first real run).
- **Release candidates:** a tag may end in `-rcN`, e.g. `v25.12.6-mg1300.2-rc1`. It builds like any other tag, is always published as a **pre-release**, and so never becomes "latest": the online upgrade does not offer it. Use `-rc1`, `-rc2`, ... for test builds of an upcoming `-mg1300.N`, and tag the final build without the suffix.

- **No release starts on its own:** a new OpenWrt release only opens an issue (*OpenWrt releases*, above). Updating `OPENWRT_REF`, checking that the patches still apply and a release candidate come first; the nightly job that tagged and built a release by itself is gone ([#137](../../../issues/137)).

How the runner is set up:

- `ubuntu-24.04` with the build dependencies installed through `apt`; no builder container. `build.sh` runs as the runner user, since OpenWrt refuses to build as root.
- The build tree lives on `/mnt`, the larger second disk of hosted runners, and some preinstalled SDKs are removed first to free space.
- **Caches** ([#94](../../../issues/94)): the compiler cache (`ccache`, in `/mnt/ccache`) and the downloaded sources (`/mnt/openwrt-dl`) are kept between runs with GitHub's cache. `build.sh` uses them only when `MG1300_CCACHE_DIR` / `MG1300_DL_DIR` are set (then with `CONFIG_DEVEL`); they never change the image, `ccache` only skips compiling what it has compiled before, byte for byte. `CCACHE_COMPILERCHECK=content`, because the toolchain is built anew every run. A cold build takes about 50 minutes; the log shows the build time and the `ccache` statistics. Caches of a branch are visible to that branch and to builds of `main` only when they were made on `main`.
- **Queues:** releases (tags and runs with `release_tag`) run one after the other in one group; test builds in a group per branch. A group keeps only one waiting run, so a test build can never push a waiting release out of the queue.
- Builds run one at a time (`concurrency`), and the workflows only need the built-in `GITHUB_TOKEN` (`contents: write`, plus `actions: write` for the watcher).

### This repository is public

What that means for builds and downloads:

- **Downloads need no login.** Release assets can be fetched by anyone, also by the router (online upgrade, [in-firmware upgrades](10-online-upgrade.md)). Workflow artifacts still need a GitHub login.
- **Build minutes are free.** Hosted runners cost nothing for public repositories. A full build from scratch still takes a few hours, so avoid re-running failed builds blindly.
- **Artifacts expire.** Workflow artifacts are kept for 90 days by default; releases stay until deleted.
- **Only the owner can push.** `main` is protected (pull request and the `test` check required, no force push), release tags `v*` cannot be moved or deleted, and workflows from outside contributors need approval before they run.

The original Gitea workflows (`.gitea/workflows/`) and the builder image (`docker/Dockerfile`) are kept for reference and for building on a self-hosted Gitea runner; GitHub ignores them.

### Staying in sync with the original repository

GitHub cannot import from the original Gitea server (it answers HTTP 403), so pull its changes from a machine that can reach it:

```sh
git remote add upstream https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300.git
git fetch upstream
git merge upstream/main
git push origin main
```


## Tests

```sh
sh tests/run.sh             # every tests/*.sh, found by name
sh scripts/shellcheck.sh    # shellcheck 0.11 over every shell script, warnings fail
```

`tests/run.sh` runs every script in `tests/`: for example `static.sh` (shell and JavaScript syntax, executable bits, pinned actions, package and keep lists), `switch.sh` (switch logic against stand-ins), `gl-upgrade.sh`, `sniffer.sh`, and `commands.sh`, which stops scripts in the image from calling commands that BusyBox on the router lacks (`paste` once emptied the Wi-Fi scan on the device while every test on the PC passed). `.shellcheckrc` sets the BusyBox dialect. The `test` workflow runs both, with a pinned shellcheck binary, on every pull request and takes about a minute. The firmware build runs only on `main`, tags and by hand, so pull requests cost almost no Actions minutes. Merge only after `test` is green.


## Staying in sync with the original

This repository started as a copy of [Agrajag.cloud/openwrt-gl-mg1300](https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300). GitHub cannot import from that server (HTTP 403), so changes have to be merged by hand from a machine that can reach it:

```sh
git remote add upstream https://git.agrajag.cloud/Agrajag.cloud/openwrt-gl-mg1300.git
git fetch upstream
git switch -c sync/upstream origin/main
git merge upstream/main        # resolve conflicts, usually in README.md and the workflows
sh tests/run.sh
git push origin sync/upstream  # open a pull request, merge when `test` is green
```

Keep `LICENSE` (GPL-2.0) and the credits at the top of this README. When the pinned OpenWrt tag moves to a release that contains the board.json commits (`220bdab34e25`, `0a91f73d5336`), delete `patches/0100` and `0101` and the check in `build.sh`. Things worth looking at on every sync: new device-tree fixes and patches, a newer pinned OpenWrt tag in `build.sh`, and whether GL.iNet's own MG1300 support has been merged into OpenWrt, which could shrink this overlay to the extras (mt76 patch, OTA, packages).

## Wiki

The pages in `docs/` are the source. A GitHub wiki is a separate git repository (`<repo>.wiki.git`), and wikis of private repositories need a paid GitHub plan, so the wiki is a copy that is made on demand:

```sh
git clone https://github.com/AIMutant/mg1300_vanilla-openwrt.wiki.git /tmp/wiki   # after enabling the wiki and creating its first page in the web UI
python3 scripts/docs-to-wiki.py /tmp/wiki
cd /tmp/wiki && git add -A && git commit -m "Sync from docs/" && git push
```

`scripts/docs-to-wiki.py` renames `docs/README.md` to `Home`, writes a `_Sidebar.md`, turns links between pages into wiki links and links to files, the README and issues into absolute GitHub URLs. Edit `docs/`, not the wiki; the next sync overwrites it.

