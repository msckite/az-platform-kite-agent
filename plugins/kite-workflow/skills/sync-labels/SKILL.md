---
name: sync-labels
description: Compares the issue labels of a GitHub repository with a label file, shows what would change and syncs them only after the user approves. Use only when the user asks to sync, set up, compare or clean up the issue labels of a repository. Never start it as part of other work, and not for adding or removing a label on one issue.
---

# Sync the issue labels

Labels are visible to everyone in the repository, and a deleted label disappears from all its issues. So always compare first,
show the result, and change something only after the user approves that exact result.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` for rules about labels.

The script [scripts/Sync-Labels.ps1](scripts/Sync-Labels.ps1) needs PowerShell 7.2 or later (`pwsh`) and the GitHub CLI (`gh`),
signed in with a login that may manage labels. If one is missing, tell the user and stop. Do not make the changes by hand instead.

## 1. Preview

Run it from the folder of the repository. This changes nothing:

```bash
pwsh -NoProfile -File "<skill folder>/scripts/Sync-Labels.ps1"
```

Add `-Repository <owner>/<name>` when the user names another repository. The script uses `.github/github-labels.jsonc` from the
default branch of the repository, or else the [default label set](assets/github-labels.jsonc) of this skill.

## 2. Ask

Show the user all of this, then ask for approval and wait:

- The name of the repository and which label file is used.
- Every label to rename, update, create or delete, with what changes.
- The labels that are kept although they are not in the label file, and any look-alikes or skipped status labels.

A rename keeps the label on its issues. The script only finds names that differ in emoji or capitals. When a kept label seems to
mean the same as a label in the file, such as `feature` and `enhancement`, mention it and let the user decide.

**The request to sync is not the approval.** The user approves after seeing the preview. If the preview says that there is nothing
to change, tell the user and skip step 3.

## 3. Apply

After a clear yes, run the same command with the code of that preview:

```bash
pwsh -NoProfile -File "<skill folder>/scripts/Sync-Labels.ps1" -ApprovalCode <code>
```

If the code no longer matches, the labels or the label file changed. Nothing was done: go back to step 1 and ask again. Never use
a code from a preview that the user did not see.

Report what the script returned, including the final comparison.

## 4. Delete, only when the user wants it

The script never deletes a label by itself. The preview can list GitHub's own default labels that nothing uses. Ask about those as
a separate question after step 3. Delete any other label only when the user names it.

Deleting can't be undone. Make a new preview with the names, separated by `|`, show how many issues and pull requests use each
label, ask for approval, and apply it with the new code:

```bash
pwsh -NoProfile -File "<skill folder>/scripts/Sync-Labels.ps1" -Delete "invalid|wontfix"
pwsh -NoProfile -File "<skill folder>/scripts/Sync-Labels.ps1" -Delete "invalid|wontfix" -ApprovalCode <code>
```

## Status labels

The labels that start with `status:` mirror the issue status through the workflow `.github/workflows/issue-status-labels.yml`.
Without that workflow they never change, so the script skips them. Do not add the workflow as part of a label
sync. Tell the user that the skill `setup-issue-workflow` can add it, and that a new sync then includes these labels.
