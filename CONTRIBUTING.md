# Contributing

Thanks for helping. The most useful contribution is a **test result from a real GL-MG1300**.

## Test reports

1. Install a [release](../../releases) as described in [docs/03-flash.md](docs/03-flash.md).
2. Run `mg1300-selftest` on the router (see [docs/04-test.md](docs/04-test.md)).
3. Pick an open test issue ([#6](../../issues/6), [#7](../../issues/7), [#8](../../issues/8), [#9](../../issues/9), [#27](../../issues/27), [#29](../../issues/29)) or open a "Hardware test report".
4. Redact serial numbers, real MAC addresses, passwords and WireGuard keys before you paste anything.

## Code and documentation

- Open an issue first for larger changes.
- Branch from `main`, one topic per pull request.
- Run the tests locally, they need only a POSIX shell, Python 3 and Node.js:

  ```sh
  sh tests/run.sh
  python3 tests/links.py
  ```

- A pull request can be merged when the `test` check is green. Changes under `rootfs/`, `files/`, `configs/`, `patches/`, `package/` or `build.sh` start an image build of about 50 minutes after the merge, so batch them.
- Documentation and code comments are in English. Commands in the docs say where they run: `$` on your computer, `#` on the router.
- Do not add code from projects without a licence, and do not add GL.iNet firmware contents.

Details on the build, the CI and the test layout: [docs/12-building-ci-tests.md](docs/12-building-ci-tests.md).

## Scope

Packet capture features are for networks and devices you own or are allowed to test.
