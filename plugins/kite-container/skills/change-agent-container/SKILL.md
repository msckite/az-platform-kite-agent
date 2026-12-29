---
name: change-agent-container
description: Changes choices of the agent container that a repository already has in .devcontainer/agent, by adding or removing features, restore commands and host-only paths or switching the base image, through a pull request after the user approves. Use when the user asks to add or remove a tool, feature, restore command or host-only path of an agent container, or to change its base image. Not for setting up a new one, for upgrading one to a newer plugin version, for new mounts, secrets, isolation checks or another machine account, or for a dev container for people. Never start it as part of other work.
---

# Change an agent container

A change to these files changes what an unattended agent can reach or run. So the user sees what it means and approves
it before anything in the repository changes.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start.

Never ask for, read or handle a token. Do not start or rebuild the container. Never merge the pull request.

The script [scripts/Edit-AgentContainer.ps1](scripts/Edit-AgentContainer.ps1) needs PowerShell 7.2 or later (`pwsh`).
It never changes the checkout.

It changes the base image, features, restore commands and host-only paths only. Do not add mounts, put a secret in the
container, remove an isolation check or upgrade the templates, also not by hand. Upgrading is the skill
`upgrade-agent-container`.

## 1. Read the current choices

- Stop when `.devcontainer/agent` does not exist: the skill `setup-agent-container` adds one.
- Start from the updated default branch. Ask what to do with changes that are not committed.

```powershell
pwsh -NoProfile -Command "& '<skill folder>/scripts/Edit-AgentContainer.ps1' -OutputFolder '<new temporary folder>'"
```

It prints the choices. When it can't read one, it stops: show the user the file and ask. Do not guess.

## 2. Build the changed files

Run the script again with a new temporary folder and only the parameters of what changes. Each takes the complete new
value, so include what stays:

| Parameter | Value |
| --------- | ----- |
| `-BaseImage` | A dev container image with the user `vscode`, `curl` and `git` |
| `-FeaturesFile` | A JSON file outside the repository with all features and their options. The GitHub CLI stays |
| `-RestoreCommand` | All shell commands that restore dependencies after the clone, or `@()` for none |
| `-HostOnlyPath` | All ignored files and folders that must not be in the container, or `@()` for none |

It lists each changed file and what changes in it. When it can't change a file, for example because of comments in the
features, stop and ask whether to edit that place by hand.

## 3. Refresh the lock file

Only when the features changed. Never write a version or digest yourself.

```powershell
devcontainer upgrade --dry-run --workspace-folder <output folder> --config <output folder>/.devcontainer/agent/devcontainer.json > <resolved file>
pwsh -NoProfile -Command "& '<skill folder>/scripts/Edit-AgentContainer.ps1' -OutputFolder '<output folder>' -ResolvedLockFile '<resolved file>'"
```

Put `<resolved file>` outside the repository. Do not run `upgrade` without `--dry-run`: it moves the pins of all
features. The script keeps the pins of the features that were locked and takes only the new ones.

Without the `devcontainer` command, ask the user to run the first line. When they can't, leave the lock file as it is
and say in the pull request that it is out of date.

## 4. Show and ask

Show the differences per file:

```powershell
git diff --no-index -- .devcontainer/agent/<file> <output folder>/.devcontainer/agent/<file>
```

Say in plain words what the change lets the agent reach or run:

- **Feature or restore command, added or changed**: it runs third-party code in the container, a restore command with the
  agent's sign-ins available. Name who publishes it.
- **Base image**: everything in the container comes from it. Name the publisher and say whether the tag can move.
- **Host-only path removed**: the isolation test no longer fails when that file is in the container. Ask about this one
  by name.
- **Removed feature or restore command**: what the agent's work may miss.

Ask whether to open a pull request with the change. **The request to change is not the approval.** Wait for a clear yes.

## 5. Open the pull request

1. Create a branch from the updated default branch, following the rules of the repository.
2. Copy only the files that the script listed from the output folder over `.devcontainer/agent`.
3. Check that `git diff` shows the approved change and nothing else.
4. Commit, push and open the pull request. Say in it what changes in what the container can reach or run.

The user reviews and merges it.

## 6. Hand over

The container keeps running with the old files. After the merge, the user updates the default branch and runs
`./.devcontainer/agent/Start-AgentContainer.ps1 -Rebuild`. Clones and sign-ins are kept.
