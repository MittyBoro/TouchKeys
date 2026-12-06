---
name: touchkeys-release
description: Package a signed Apple silicon build of TouchKeys and publish or resume a versioned GitHub Release with a verified ZIP and checksum.
---

# Release TouchKeys on GitHub

## Select the source

Use the requested version and commit. Check [Info.plist](../../../Info.plist), existing tags and GitHub Releases. The project uses `v<CFBundleShortVersionString>` for the tag and `TouchKeys <version>` for the release title. For a new version, update the marketing version and increment the numeric `CFBundleVersion` before committing. For an existing tag, resolve its commit and use its recorded versions. Build from the exact release commit with clean source inputs. A separate clean checkout works when the current tree contains other edits.

## Build and package

Follow the [build skill](../touchkeys-build/SKILL.md) to sign with the project identity and run the self-check. From the verified checkout on the signing Mac, package the signed bundle as follows. Use fresh output for a new build and keep any previous draft assets available for comparison.

```sh
version=$(plutil -extract CFBundleShortVersionString raw TouchKeys.app/Contents/Info.plist)
tag="v$version"
archive="TouchKeys-$version-macOS-arm64.zip"
out=$(mktemp -d)
ditto -c -k --noextattr --norsrc --keepParent TouchKeys.app "$out/$archive"
(cd "$out" && shasum -a 256 "$archive" > SHA256SUMS.txt)
ditto -x -k "$out/$archive" "$out/unpacked"
codesign --verify --strict --verbose=2 "$out/unpacked/TouchKeys.app"
```

Confirm the unpacked bundle's identifier, version, build number and signing certificate match the intended build. Write notes covering user-visible changes since the previous tag, the minimum macOS version from the bundle, Apple silicon support and the actual signing and notarization status. Link both READMEs at the release tag.

## Publish and verify

1. Verify the destination repository and push the release commit to the intended branch using the [push skill](../touchkeys-push/SKILL.md). Create the version tag at that exact commit if absent. Push only that tag and verify the remote tag resolves to the same commit, peeling annotated tags. If an existing tag points elsewhere, stop and report both SHAs.
2. Inspect the release for that tag in `MittyBoro/TouchKeys`. If absent, create a draft with the existing tag, for example with `gh release create "$tag" --repo MittyBoro/TouchKeys --verify-tag --draft --title "TouchKeys $version" --notes-file "$notes_file"`, where `notes_file` contains the release notes. On retry, resume the matching draft. Upload the ZIP and `SHA256SUMS.txt`; compare any existing assets by name and SHA-256 before uploading missing ones. A conflicting asset needs resolution before publication.
3. Verify both assets against the local files, then publish the draft when the user requested publication. If the release is already public, verify the existing release before taking further action. Re-read GitHub after an interrupted upload or publication to establish what succeeded.
4. Confirm the public release points to the intended tag. Download both assets to a fresh directory, run `shasum -a 256 -c SHA256SUMS.txt` there and compare the ZIP digest with the local release digest. Return the public release URL, tag and verified checksum.
