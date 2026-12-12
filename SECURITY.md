# Security policy

## Supported versions

Only the latest release of this repository is supported. Security fixes of OpenWrt itself arrive with the next pinned OpenWrt release.

## Reporting a vulnerability

Please do not open a public issue. Use GitHub's private reporting: **Security → Report a vulnerability** on this repository.

Include the release version, what you found and how to reproduce it. Do not include real keys, passwords or serial numbers.

## Scope

In scope: the scripts and configuration in this repository (`rootfs/`, `files/`, `package/`, the CI workflows, the release and online-upgrade logic).

Out of scope: vulnerabilities in OpenWrt, the Linux kernel or packages themselves; report those upstream.
