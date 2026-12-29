---
name: setup-agent-container
description: Gives a repository its own agent container for the user's own GitHub machine account, by adding the files in .devcontainer/agent through a pull request after the user approves. Use when the user asks to set up, add or create an agent container, dev container for an agent or sandbox for unattended Claude Code work in a repository. Not for a dev container for people or for the GitHub App. To change an existing agent container, use the skill change-agent-container, to upgrade one, the skill upgrade-agent-container, when one does not start, the skill troubleshoot-agent-container, and to remove one, the skill remove-agent-container. Never start it as part of other work.
---

# Set up an agent container

The container decides what an unattended agent can reach. So the user sees every file and approves it before anything is
written.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start.

Never ask for, read or handle a token. The user creates it and pastes it in their own terminal. Do not start the container or
sign in yourself.

The script [scripts/New-AgentContainer.ps1](scripts/New-AgentContainer.ps1) needs PowerShell 7.2 or later (`pwsh`). Run it
from the root of the repository.

## 1. Inspect

- The repository: `gh repo view --json nameWithOwner,defaultBranchRef`.
- Stop when the repository belongs to a personal account, so when `gh api "repos/{owner}/{repo}" --jq .owner.type` returns
  `User`. The container needs an organization that the machine account is a member of: an outside collaborator of a personal
  account can't use a fine-grained token, and an owner is an administrator, which the isolation test refuses.
- Stop when `.devcontainer/agent` exists. This skill does not change an existing agent container. To change its tools or
  paths, use the skill `change-agent-container`. To bring it up to the current version of this plugin, use the skill
  `upgrade-agent-container`.
- The tools the work needs: project files, build scripts, CI workflows and the contributor documentation.
- The commands that restore dependencies after a clone, such as `dotnet restore <project>` or `npm ci`.
- Ignored files and folders that hold local settings or secrets, from `.gitignore`, such as `config`. The isolation test fails
  when one of them is in the container.
- Whether a ruleset requires a pull request on the default branch:
  `gh api "repos/{owner}/{repo}/rules/branches/<default-branch>"`. Without it the container refuses to start Claude Code. Tell
  the user; the skill `setup-issue-workflow` of the plugin `kite-workflow` can add the rulesets.

## 2. Check the machine account

Ask for the login of the user's GitHub machine account when they did not name it. Never assume one, such as
`msckite-agent`: whoever controls the account controls its tokens.

```bash
gh api "users/<login>" --jq '{login, id, type}'
gh api user --jq .login
gh api -i "orgs/<owner>/members/<login>"
```

Stop, before you write any file, when:

- The account does not exist: the first command returns `404`.
- Its `type` is not `User`.
- It is the user's own account. When `gh` is signed in with that login, ask whether it is a separate machine account,
  and stop when it is the account the user works with.
- It is not a member of the organization: the last command does not return `204`. A `302` or `404` can also mean that
  your login can't see the members, or that an invitation is not accepted yet. Say so.

Then tell the user how to fix it, as under "The machine account" in [assets/README.md](assets/README.md). Do not create
an account, invite it or change its role yourself.

Pass the `login` and `id` of the first command as `-AgentLogin` and `-AgentId`.

### The list of the approval workflow

When the default branch has `.github/workflows/human-approval.yaml`, the approval of the account must not count. Read both files
from the default branch, after `git fetch`:

```bash
git show origin/<default-branch>:.github/workflows/human-approval.yaml
git show origin/<default-branch>:.github/kite-workflow.json
```

- The workflow does not mention `kite-workflow.json`: it keeps its own list. Tell the user to update the workflow, for example
  as described for the skill `setup-issue-workflow` of the plugin `kite-workflow`, and until then to add the login to the
  `agents` list in it.
- The login is in `agentLogins`, in any case of letters: nothing to do.
- The login or the whole file is missing: offer to add it to `.github/kite-workflow.json`, keeping the other entries. This has
  its own approval, apart from the container files. After a yes, add it to the pull request of step 5. A human merges it.

## 3. Propose

Propose the base image, the features, the restore commands and the host-only paths, each with its reason. The defaults are a
.NET 8 image with PowerShell and modules, the GitHub CLI and Node.js. Drop what the repository does not use.

The base image must be a dev container image with the user `vscode`, `curl` and `git`, such as
`mcr.microsoft.com/devcontainers/base:ubuntu`. For other features than the default ones, write them as a JSON object to a
temporary file outside the repository, such as `{"ghcr.io/devcontainers/features/node:2": {}}`, and pass it with
`-FeaturesFile`.

## 4. Show and ask

Run this to show the files. It changes nothing:

```bash
pwsh -NoProfile -Command "& '<skill folder>/scripts/New-AgentContainer.ps1' -Repository <owner>/<name> -AgentLogin <login> -AgentId <id> -RestoreCommand '<command>' -HostOnlyPath '<path>'"
```

Add `-BaseImage` and `-FeaturesFile` when they differ. Show the user the files and ask whether to open a pull request with
them. **The request to set up is not the approval.** Wait for a clear yes.

## 5. Open the pull request

1. Create a branch from the updated default branch, following the rules of the repository.
2. Run the same command with `-Write`. It never overwrites a file.
3. Make the scripts executable in git: `git add` the files, then
   `git update-index --chmod=+x .devcontainer/agent/*.sh`.
4. Commit, push and open the pull request. Say in it what the container can reach.

The user reviews and merges it. Never merge it yourself.

## 6. Hand over

Tell the user what a human does next, as described in `.devcontainer/agent/README.md`: give the machine account the Write role,
list it in `agentLogins` of `.github/kite-workflow.json` when the repository has a `human-approval` workflow, create the fine-grained token, have it approved and run `./.devcontainer/agent/Start-AgentContainer.ps1` after the merge.
