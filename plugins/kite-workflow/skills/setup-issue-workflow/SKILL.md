---
name: setup-issue-workflow
description: Sets up the issue workflow in a GitHub repository by adding the missing status workflow, issue form and pull request template through a pull request, only after the user approves. Can also turn on branch deletion and merge protection. Use when the user asks to set up, add or enable the issue workflow, issue statuses or status labels in a repository, or asks why issue statuses or status labels do not work. Not for creating a repository or setting up anything else in it. Never start it as part of other work.
---

# Set up the issue workflow

This changes files and settings that everyone in the repository sees. So always compare first, show the result, and change only
the parts the user approves after seeing it.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start.

The script [scripts/Initialize-IssueWorkflow.ps1](scripts/Initialize-IssueWorkflow.ps1) needs PowerShell 7.2 or later (`pwsh`) and the
GitHub CLI (`gh`), signed in as an administrator of the repository. A GitHub App for agents usually may not add workflows or
change settings. If something is missing, tell the user and stop. Do not make the changes by hand instead.

## 1. Preview

Run it from the folder of the repository. This changes nothing:

```bash
pwsh -NoProfile -File "<skill folder>/scripts/Initialize-IssueWorkflow.ps1"
```

Add `-Repository <owner>/<name>` when the user names another repository. Add `-WithProtection` when the user wants merge
protection, and keep it in every later command.

With `-WithProtection`, first ask which GitHub machine accounts the agents use, and pass them as
`-AgentLogin <login>,<login>` in every command. The approval of those accounts never counts. Never assume a login, and check
each one with `gh api "users/<login>" --jq '{login, type}'`: a typing mistake would let the approval of the real account
count. Leave the parameter out only when the user says that no agent uses a machine account.

The script adds them to `.github/kite-workflow.json` and never changes an existing file. When the repository already has that
file, check that it lists the accounts and tell the user when it does not. When the repository already has a
`human-approval` workflow that does not mention `kite-workflow.json`, it keeps its own list: tell the user that updating the
workflow is up to them.

## 2. Ask

Show the user the name of the repository, any warnings, and what the preview says about each part. Then ask which parts to apply:

- **Files**: one pull request with the missing files. Existing files are never changed. If the repository has no commits yet, a
  `README.md` goes to the default branch directly. Say that clearly.
- **BranchDeletion**: a repository setting that deletes the branch of every merged pull request.
- **Protection**: rulesets that require a pull request, the approval of a human and a squash merge. They apply to everyone
  and to every branch except `agent/**`, so people can no longer push directly to their own branches such as `feat/...`. Someone who
  works alone can't approve their own pull requests, so an administrator then has to bypass the rule at every merge. Only
  recommend it when a second person reviews, or when the agent opens pull requests as a GitHub App.

**The request to set up is not the approval.** Wait for a clear yes for each part. If there is nothing to set up, say so and stop.

## 3. Apply

Run the same command for each approved part, with the code of that part:

```bash
pwsh -NoProfile -File "<skill folder>/scripts/Initialize-IssueWorkflow.ps1" -Part <part> -ApprovalCode <code>
```

If the code no longer matches, something changed. Nothing was done: go back to step 1 and ask again. Never use a code from a
preview that the user did not see.

Report what the script returned and give the link to the pull request. The user reviews and merges it. Never merge it yourself.

## 4. After the merge

1. Run the preview again. The files must now be present.
2. If the user wanted merge protection, ask for approval of that part now. It comes last, because it needs the workflow and
   `.github/kite-workflow.json` from the pull request on the default branch.
3. Offer to sync the labels with the skill `sync-labels`, which now includes the `status:` labels. That has its own approval.
4. If the repository already has issues, offer to give them their status label after the label sync:

   ```bash
   gh workflow run issue-status-labels.yml --repo <owner>/<name>
   ```

Issue statuses are in public preview on GitHub. If the workflow reports that an issue has no status, tell the user that GitHub
does not offer them there yet.
