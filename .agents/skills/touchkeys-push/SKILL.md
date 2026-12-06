---
name: touchkeys-push
description: Push committed TouchKeys changes to the intended GitHub branch and verify the remote commit.
---

# Push a TouchKeys branch

1. Identify the source commit, destination branch and push URL using `git status -sb`, `git branch -vv` and `git remote get-url --push origin`. The project repository is `MittyBoro/TouchKeys`. Use the requested destination or the branch’s established upstream. For a new branch, publish under its own name unless the user specifies another destination.
2. Fetch the destination and review the outgoing range. A push publishes every outgoing commit on the branch. If that includes unrelated work outside the request, resolve the scope before pushing. If the branch is already at the expected remote SHA, report that result.
3. Push the specific branch, for example `git push origin "HEAD:refs/heads/$branch"` with `branch` set to the destination. For a non-fast-forward rejection, fetch again and inspect both histories. Integrate compatible changes within scope and rerun affected checks. Preserve remote history. If branch protection requires a pull request, use the authorized review workflow or report the restriction.
4. Read the branch back with `git ls-remote --heads origin "refs/heads/$branch"` and compare it with the intended commit. After a timeout, do this before retrying. Report the repository, branch and verified SHA. Tag and release publication belong to the [release workflow](../touchkeys-release/SKILL.md).
