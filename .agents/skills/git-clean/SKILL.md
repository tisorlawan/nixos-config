---
name: git-clean
description: Use when the user asks to clean git.
---
Remove MY remote and local git branch and worktrees that is already merged to main/master. Pull main/master first, so the merge check uses the current branch.
DONT remove branches/worktrees that contain uncommited work or unmerged commit.
