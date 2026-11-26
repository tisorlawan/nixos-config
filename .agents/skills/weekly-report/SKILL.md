---
name: weekly-review
description: Summarize work activity from Monday through today across GitHub (tiso-so), T3 Code history, Google Chat, Google Calendar, and local repositories, propose categorized accomplishments, meetings, and new TODOs for review, and update ~/.rice/notes/TODO.org after user confirmation. Use when the user asks to check their work this week, draft a weekly report, or roll over TODO.org.
disable-model-invocation: true
---

# Weekly work review

Collect the user's work activity from Monday of the current week through today (local time `+07:00`), present a clean draft for review, and update `~/.rice/notes/TODO.org` only after explicit confirmation.

## 1. Gather activity (Monday through today)

Check these sources in parallel where possible, and omit purely personal items (dotfiles, personal finance, study, local OS troubleshooting).

### GitHub (`tiso-so`) and local repositories

- Verify `gh` is authenticated as `tiso-so`.
- Collect all authored PRs (merged and open), closed issues, and published releases updated since Monday across every repository the user touched.
- Collect reviewed PRs by others. `reviewed-by:tiso-so` returns PRs reviewed in earlier weeks, so verify each candidate's review submission date via `repos/<owner>/<repo>/pulls/<n>/reviews` and keep only reviews submitted on or after Monday. Exclude `tiso-so`'s own PRs.
- Scan local git repositories under `~/Documents/` (and active worktrees) for commits authored by the user since Monday, especially unpushed commits on local branches. Ignore `T3 Code` checkpoint commits.
- Group work dynamically by project or repository (for example, split monorepo packages like `gllm-privacy` or `gllm-evals` into their own project categories, and match existing `** <Project>` names in `~/.rice/notes/TODO.org` when a project already appears there).

### T3 Code history

- Call `t3_project_list` and `t3_thread_list` (`allProjects: true`) for threads updated since Monday.
- Read work-related threads that do not map to a single PR (such as docs, presentations, model experiments, evaluations, and incident investigations) to capture non-PR accomplishments and open follow-ups.
- Check `~/.claude/projects` and `~/.codex/sessions` modified since Monday only if standalone sessions exist outside T3 Code.

### Google Chat and Google Calendar (read-only via `browse`)

- Check `browse` status first. If it is reconnecting, wait a few seconds and retry once.
- Open background tabs with slug IDs (for example `work-chat` and `work-cal`) and close every tab you open before replying.
- **Google Chat (`https://chat.google.com/`):** strictly read-only. Never type into a message composer or send anything. Check `Mentions`, `from:me` search results since Monday, and recent spaces/DMs to capture cross-team discussions, reviews, requests, and follow-ups.
- **Google Calendar (`https://calendar.google.com/calendar/u/0/r/week/<YYYY>/<M>/<D>` using Monday's date):** extract titles of work meetings from Monday through today.
  - Skip working-location entries (Office, Home), tasks, solo focus blocks with no other attendees, unaccepted events, future events after today, and personal events.
  - List each recurring meeting once.

### Existing `TODO.org`

- Read the top week section of `~/.rice/notes/TODO.org` to compare current open `TODO`s against completed work and newly discovered follow-ups.

## 2. Present draft for review

Answer in the clean categorized format below, creating one heading per active project or workstream from this week. Do not edit `~/.rice/notes/TODO.org` yet.

```markdown
## Weekly report (<Mon Date> to <Today Date>, <YYYY>)

### <Project or workstream>

- <Concise outcome-focused bullets with clickable PR links>

### Presentations and cross-team support

- <Non-PR deliverables, briefings, and technical reviews, if any>

### Meetings

- <Flat list of work meeting titles this week>

### Code reviews

- Reviewed <N> merged PRs in `<repo>`: [#<n>](<url>), ...

### In progress

- <Open PRs or unpushed work>

### Proposed new TODOs

- **<Project>:** <Open follow-up spotted in chats, GitHub, or local repos that is not yet in TODO.org>
```

Note any sources that could not be checked (for example, if Gmail was not inspected or `browse` was offline), then ask the user to review and edit the list.

## 3. Confirm and update `~/.rice/notes/TODO.org`

After the user replies with their edited list:

1. Ask whether they want to update `~/.rice/notes/TODO.org` and roll over to next Monday (`* <Next Monday> <Month> <YYYY>`).
2. Present a clear confirmation summary grouped into three lists before writing anything:
   - **Add:** `DONE` items to log under the finished week and new `TODO` items to add under next Monday.
   - **Dedupe:** exact duplicate links, duplicate headings, or split project sections to merge. Keep ambiguous near-duplicates unless the user confirms removing them.
   - **Delete or mark done:** existing `TODO` items that are now completed or obsolete. Check PR merge dates before closing a `TODO` because a PR merged in an earlier week may track follow-up work.
3. Wait for explicit confirmation on what to add, dedupe, and delete.
4. Check `~/.rice` git branch and status (warn if behind remote), then update `~/.rice/notes/TODO.org` matching its existing org-mode conventions:
   - New week header at line 1 (`* <Next Monday> <Month> <YYYY>`) holding all carried-over open `TODO`s and confirmed new `TODO`s.
   - Finished week section directly below (`* <This Monday> <Month> <YYYY>`) holding only `DONE` items, with merged PRs as `*** DONE [<PR title>](<PR url>)` (newest first) and reviewed PRs under `*** DONE Review PR` as `**** DONE [<PR title>](<PR url>)`.
5. Read back the updated sections to verify no unintended lines were dropped, and report the exact changes.
