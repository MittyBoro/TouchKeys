# Developing TouchKeys

## Commit messages

Write commit subjects and bodies in English.

## Build on a Mac

Use Apple silicon and Xcode or Command Line Tools with a macOS SDK and Swift compiler that support the `arm64-apple-macos27.2` target. Run commands from the repository root. The build uses the toolchain selected by `xcrun`.

```sh
xcrun --show-sdk-version
xcrun swiftc --version
security find-identity -v -p codesigning
```

[build.sh](build.sh) selects a specific certificate by fingerprint. Signing requires its private key in the local Keychain. For a separate development build on another Mac, choose your own code-signing identity in a local copy of the script beside the original. The resulting app has a different identity and may need its own Accessibility approval. Keep the existing identity for updates to the installed TouchKeys.

```sh
./build.sh
codesign --verify --strict --verbose=2 TouchKeys.app
./TouchKeys.app/Contents/MacOS/TouchKeys --check
```

The script compiles into `.build/`, stages a complete app in a temporary directory, verifies its signature and replaces the repository’s `TouchKeys.app`. Installing or launching that bundle is a separate step. To try it from the workspace, quit any running TouchKeys via settings first, then run `open ./TouchKeys.app`. For regular use, keep one installed copy at a stable path such as `~/Applications/TouchKeys.app`.

If strict verification reports `com.apple.FinderInfo` or a resource fork on a bundle under Documents, verify a copy without Finder metadata. This preserves the original for inspection.

```sh
verify_dir=$(mktemp -d)
ditto --noextattr --norsrc TouchKeys.app "$verify_dir/TouchKeys.app"
codesign --verify --strict --verbose=2 "$verify_dir/TouchKeys.app"
```

## Check a change

- **Without a signing key** you can check both source languages with the commands below. This checks compilation syntax and Swift types only.
- **With a built app** use `--check` for gesture replays, Fn shortcut mappings and trackpad startup. It reports each result and exits with a nonzero status if any check fails. The hardware result requires a working trackpad in the local Mac session.
- **With the signed app running**, test the affected action in its normal context. For a preference change, switch it off and on, then reopen settings. For input changes, also try a nearby unbound gesture or key combination. Restore the original preference after testing.

```sh
mkdir -p .build/cache
xcrun clang -target arm64-apple-macos27.2 -fsyntax-only Sources/Input.c
xcrun swiftc -target arm64-apple-macos27.2 -module-cache-path .build/cache \
  -import-objc-header Sources/Input.h -typecheck Sources/*.swift
```

## Artwork and documentation

The editable app icon lives in [Resources/TouchKeys.icon](Resources/TouchKeys.icon). The build copies the prepared asset catalog, ICNS file and template SVG into the bundle. After updating the ICNS artwork, refresh the shared README image with the command below and check the [English](README.md) and [Russian](README.ru.md) pages.

```sh
sips -s format png -z 256 256 Resources/TouchKeys.icns --out docs/assets/touchkeys.png
```

See [AGENTS.md](AGENTS.md) for the source map and task-specific development workflows.
