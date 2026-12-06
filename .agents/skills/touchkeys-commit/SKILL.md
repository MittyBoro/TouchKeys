---
name: touchkeys-commit
description: Record requested TouchKeys changes as a local Git commit with an English message.
---

# Commit a TouchKeys change

1. Inspect the branch, working tree and index with `git status -sb`, `git diff` and `git diff --cached`. Identify the files or hunks covered by the request, including relevant new files. Preserve unrelated edits and anything the user already staged.
2. Choose checks for the actual diff using [CONTRIBUTING.md](../../../CONTRIBUTING.md). For README edits, resolve changed links and image paths in both languages when applicable. For an app change, use the relevant source, build or behavior checks.
3. Stage the intended changes and review the exact patch that will be committed. Keep generated bundles and release archives in their ignored output paths. If unrelated work is staged, isolate the requested commit using explicit paths for whole-file changes or a temporary index for partial files.
4. Write the subject and any body in English. Use a short imperative subject describing the change, such as `Add Russian settings screenshots`. Inspect the resulting commit and working tree, then report its short SHA and checks. A local commit completes a commit-only request.
