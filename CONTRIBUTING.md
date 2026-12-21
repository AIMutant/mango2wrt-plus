# Contributing

Thanks for helping. The most useful contribution is a **test result from a real GL-MG1300**.

## Test reports

1. Install TravelWrt as described in [docs/02-download.md](docs/02-download.md) and [docs/03-flash.md](docs/03-flash.md).
2. Run `mg1300-selftest` on the router (see [docs/04-test.md](docs/04-test.md)).
3. Pick an [open test issue](../../issues) (for example [#7](../../issues/7) switch and WireGuard, [#8](../../issues/8) USB power, [#27](../../issues/27) capture page, [#29](../../issues/29) theme, [#36](../../issues/36) ad blocking) or open a "Hardware test report".
4. Redact serial numbers, real MAC addresses, passwords and WireGuard keys before you paste anything.

## Code and documentation

- Open an issue first for larger changes. Pick the form that fits: bug report, feature request, hardware test report, documentation or question; security problems go privately through [SECURITY.md](SECURITY.md).
- Branch from `main`, one topic per pull request.
- Run the tests locally. They need a POSIX shell and Python 3; with Node.js installed they also check the syntax of the LuCI views (skipped otherwise, the CI always runs it). `scripts/shellcheck.sh` needs shellcheck 0.11 and must report no warnings:

  ```sh
  sh tests/run.sh
  python3 tests/links.py
  sh scripts/shellcheck.sh
  ```

- Scripts under `rootfs/` run on BusyBox ash: no bashisms, and only commands the router has (`tests/fixtures/missing-on-router.txt` lists the ones it lacks, `tests/commands.sh` checks it).

- A pull request can be merged when the `test` check is green. Merges start no build; a test build or a release (a few minutes, with OpenWrt's SDK; the images come from openwrt-mango2) is started by hand. A new file under `rootfs/` goes into the `files.list` of one package in `packages/` (`tests/packages.sh` checks it).
- Documentation and code comments are in English. Commands in the docs say where they run: `$` on your computer, `#` on the router.
- Do not add code from projects without a licence, and do not add GL.iNet firmware contents.

Details on the build, the CI and the test layout: [docs/12-building-ci-tests.md](docs/12-building-ci-tests.md).

## Scope

Packet capture features are for networks and devices you own or are allowed to test.
