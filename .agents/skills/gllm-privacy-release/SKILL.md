---
name: gllm-privacy-release
description: Draft gllm-privacy release notes from package-scoped commits in GDP-ADMIN/gl-sdk and ask for approval first. After approval, check CI, create the package release, watch the uploads, and send a desktop notification. Use when the user asks to release gllm-privacy or says "gllm-privacy release".
---

# Release gllm-privacy

Release only `gllm-privacy` in `GDP-ADMIN/gl-sdk`. Unlike `mab-release`, the tag starts package builds and uploads, not a production deploy. Make review of the release notes the first user decision.

## Draft the release notes and ask first

1. Use a `gl-sdk` checkout. Verify its remote, branch, and working tree. Fetch `origin/main` and the tags, then pin the full SHA of `origin/main` as `$SHA`. Do not edit source files or switch the user's branch.
2. Find the most recently published GitHub Release whose tag starts with `gllm_privacy-v`, including prereleases but not drafts. Use its tag as `$PREV`, even if other packages have newer releases. Confirm `$PREV` is an ancestor of `$SHA`. Use the requested PEP 440 version for `$TAG`, or propose the next patch from the latest stable privacy version. Do not take the version from `pyproject.toml`.
3. Include only commits whose subject is a conventional commit with the exact scope `gllm-privacy`, such as `fix(gllm-privacy): ...` or `feat(gllm-privacy)!: ...`. The commit subject decides scope, not the PR title, files changed, or commit body. Include a matching subject even if the commit did not touch `libs/gllm-privacy/`. If the range has no matches, report that there is nothing to release and stop.

   ```bash
   git log --format='%H%x09%s' "$PREV..$SHA" |
     awk -F '\t' '$2 ~ /^[a-z][a-z0-9-]*\(gllm-privacy\)!?: [^[:space:]]/'
   ```

4. Write notes in the [SDK release notes format](https://github.com/GDP-ADMIN/gl-sdk/blob/main/.claude/skills/release-tag/SKILL.md). Under `## What's Changed`, list only matching commits, linking their PRs or, for direct commits, the commits themselves. Under `### Summary`, use the PR's `release-note` and `release-note-breaking` markers from the [PR template](https://github.com/GDP-ADMIN/gl-sdk/blob/main/.github/pull_request_template.md). Write one user-facing sentence per relevant change, omit `internal` changes from the summary, and include migration steps for breaking changes. If a marker is missing, read the matching change and write the note from it. Do not add a summary section if all changes are internal. End with the standard `**Full Changelog**` link to `$PREV...$TAG`.
5. Put `<!-- release-notes:hand-filled -->` at the top of the notes file. The SDK's automatic rewrite selects PRs by file path, so the marker tells it to keep the approved, subject-scoped notes. Run `.github/release_notes/extract.py --clean "$NOTES"` with Python 3. Show the exact notes, proposed tag, previous tag, and pinned SHA, then ask whether to use those notes. Stop for explicit confirmation before checking CI or creating anything. If the user requests changes, show the revised notes and ask again.

## Publish after approval

Check that the included PRs passed `gl-sdk-pr-gllm-privacy-3-12 (gdp-labs)` and `gl-sdk-pr-gllm-privacy-3-13 (gdp-labs)` on their final head commits before the squash merge. If a matching commit has no PR, say so; do not substitute an unrelated check. Do not publish if either expected PR check is missing or did not pass.

Verify that the approved notes are present and pass `.github/release_notes/extract.py --verify "$NOTES"` with Python 3. If another privacy release appeared after drafting, refresh the notes and ask for approval again. If `main` moved, release only the approved SHA and tell the user that later commits are excluded. If the tag already exists on GitHub, do not recreate or move it. If the same release already exists, verify its target before resuming the publish watch.

```bash
gh release create "$TAG" --repo GDP-ADMIN/gl-sdk --target "$SHA" \
  --title "$TAG" --notes-file "$NOTES"
```

Use the user's authenticated `gh` session, not the Actions `GITHUB_TOKEN`. Stop if the command fails. If the result is uncertain, inspect the remote release and tag before retrying. Once created, verify the tag resolves to `$SHA` and record the release URL. A GitHub Release does not mean the package has published.

## Watch the package uploads

Use a bounded background command that reports status every 30 seconds. Allow up to 20 minutes for each build or workflow run to appear and up to 90 minutes total. Watch the following in parallel:

| Publisher | What must pass |
|---|---|
| Google Cloud Build | `gl-sdk-push-tag-gllm-privacy-3-12 (gdp-labs)` and `gl-sdk-push-tag-gllm-privacy-3-13 (gdp-labs)` |
| GitHub Actions | `Build Binary` for the push of this tag, including the Windows and macOS upload jobs for Python 3.12 and 3.13 |

Discover Cloud Build IDs and regions from the `details_url` of checks on the pinned SHA. Read every page so unrelated monorepo checks cannot hide the publishing builds. Use `filter=all` to see reruns.

```bash
gh api --paginate \
  "repos/GDP-ADMIN/gl-sdk/commits/$SHA/check-runs?per_page=100&filter=all" \
  --jq '.check_runs[] | select(.app.slug == "google-cloud-build") |
    select(.name | test("^gl-sdk-push-tag-gllm-privacy-3-(12|13)")) |
    [.name, .details_url] | @tsv'
```

Confirm the tag and SHA on each build before counting it. Different releases can share a commit. Use the latest attempt for each expected build that matches both values. Require `SUCCESS` on both builds.

```bash
gcloud builds describe "$BUILD_ID" --project=gdp-labs --region="$REGION" \
  --format='value(substitutions.TAG_NAME,substitutions.COMMIT_SHA,status)' --quiet
```

Resolve the Actions run by workflow, tag, SHA, and push event. Require a successful conclusion and check that all four `Upload Package To Pypi Registry` matrix jobs succeeded. If `gh` or `gcloud` cannot confirm a result, report that publisher as unverified, not successful.

```bash
gh run list --repo GDP-ADMIN/gl-sdk --workflow build-binary.yml \
  --branch "$TAG" --commit "$SHA" --event push \
  --json databaseId,status,conclusion,url
gh run view "$RUN_ID" --repo GDP-ADMIN/gl-sdk --json jobs,conclusion,url
```

Report the release URL and the result of each of the three publishers. Send one status notification when the watch ends with `notify-send -t 60000 'gllm-privacy' "$MESSAGE"`. Name any failed, missing, or unverified build in the message. Do not treat a notification failure as a publish failure. Do not delete the tag, create another tag, or rerun builds to recover from a publish failure without user approval.
