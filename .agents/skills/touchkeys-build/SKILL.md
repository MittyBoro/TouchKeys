---
name: touchkeys-build
description: Build, sign, verify or update the native TouchKeys macOS bundle and diagnose build or trackpad self-check failures.
---

# Build and verify TouchKeys

Follow the commands in [CONTRIBUTING.md](../../../CONTRIBUTING.md). The build uses direct clang and swiftc invocations, a C bridging header and precompiled icon resources. The toolchain target in [build.sh](../../../build.sh) and the minimum version in [Info.plist](../../../Info.plist) should agree.

- For compiler errors, run the source checks in the development guide to separate Swift or C issues from packaging issues.
- For signing errors, compare the selected fingerprint with the available code-signing identities and confirm its private key is available. Preserve the existing certificate requirement and bundle ID for an in-place update.
- For `--check` failures, distinguish an incorrect shortcut mapping or replay result from `trackpad=false`. The latter is a device startup check and needs a local GUI session with a compatible trackpad. Raw contact records depend on the arm64 layout of the system MultitouchSupport framework.
- For a requested installation, verify the staged signature and self-check before replacing the installed copy. Quit the old process, keep its bundle available until the new copy runs, and launch the installed path. Confirm the new process path and bundle version.
- When comparing resource use, launch the utilities under the same conditions, close settings windows and use the same warm-up and sampling interval. Report physical memory footprint and CPU time over that interval along with versions and elapsed time.

A documentation-only change can be checked by resolving local links, inspecting the logo and comparing feature descriptions with the current bindings.
