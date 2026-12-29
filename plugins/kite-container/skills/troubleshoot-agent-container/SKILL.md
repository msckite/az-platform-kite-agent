---
name: troubleshoot-agent-container
description: Explains why the agent container in .devcontainer/agent did not start or failed an isolation check, from the output of the start script that the user pastes, and gives the commands and fixes. Use when the user shares such output, a FAIL or WARN line or an error of Start-AgentContainer.ps1, or says that the agent container does not start. Not for setting up, changing or upgrading an agent container, and not for a dev container for people.
---

# Troubleshoot an agent container

A check that fails has found something. Fix what it found. Never remove or weaken a check, and never start Claude Code
around the start script to get past it.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start.

Never ask for, read or handle a token. Do not start, stop or rebuild the container and run nothing inside it: give the
user the commands.

## 1. Get the output

Ask the user to paste the output of `./.devcontainer/agent/Start-AgentContainer.ps1`, from the command to the last line,
when you don't have it. Ask them to leave out tokens, sign-in codes and other private text. When a token is in it anyway,
do not repeat it and tell them to revoke it.

Put none of the output in an issue, commit or pull request as it is. Quote only the lines that are needed, without names,
paths or addresses of the user.

## 2. Read the files of the repository

Read `Start-AgentContainer.ps1`, `test-isolation.sh`, `clone.sh`, `post-create.sh` and `devcontainer.json` in
`.devcontainer/agent`. They decide what really ran: they can be older than this skill or changed by the repository. When a
message below is not in them, or the output has one that is not below, go by the files.

`<agent>` below is the login of the machine account, which is in the check `gh is signed in as <agent>` of
`test-isolation.sh`.

## 3. Find the cause

Start at the first error, because later ones often follow from it. All `FAIL` lines come from one run, so handle each.

### The start script stops

| Message | Likely causes | Fix |
| ------- | ------------- | --- |
| `'docker' is not installed` or `'devcontainer' is not installed` | Not installed, or not on `PATH` in this terminal | Install it as in `.devcontainer/agent/README.md`, then open a new terminal |
| `Docker does not respond` or `The container did not stop` | Docker Desktop is not running | `docker info` shows whether it answers |
| `The container did not start` | The message names Docker, but the cause is in the lines above it: Docker is off, an image or feature can't be downloaded, the build failed, or `post-create.sh` failed, such as at the install of Claude Code or `kite-workflow` | Fix that cause and run the start script with `-Rebuild` |
| `The sign-in failed` | The sign-in was cancelled, or the token was not accepted | Run the start script again. Check that the token has not expired |
| `The clone or restore failed` | See the lines above it. `Repository not found` or `403`: the token does not cover the repository, or the organization has not approved it yet. `already exists and is not an empty directory`: an earlier clone stopped halfway. Any other error: a restore command failed | Fix the token or the restore command. For a half clone, the user removes the workspace volume, as in the container README |
| `An isolation check failed, so Claude Code was not started` | One or more `FAIL` lines above it | See the next table |
| `$'\r': command not found` | A script has Windows line endings | Keep `.devcontainer/agent/*.sh text eol=lf` in `.gitattributes`, check the files out again and run with `-Rebuild` |

To change restore commands, features or the base image, use the skill `change-agent-container`.

The warning `kite-workflow was not updated` does not stop the start: the installed version is used.

### A check fails

| Line after `FAIL` | Likely causes | Fix |
| ----------------- | ------------- | --- |
| `gh is signed in as <agent>` | Signed in with the token of another account, or GitHub did not answer | Sign out, run the start script again and use the token of `<agent>` |
| `gh has exactly one login` | A second account was added in the container | Sign out of each account and sign in once |
| `gh uses a fine-grained token` | A classic token or a sign-in through the web browser | Sign out, revoke that token or authorization, and paste a fine-grained token |
| `git authenticates with the same token` | The git credential settings in the container were changed, or `gh` is signed out | Run with `-Rebuild`, which sets them again |
| `the account can write to` | No Write role, the token does not include the repository or has another resource owner, or its approval is pending | Give `<agent>` the Write role, or create the token as in the container README |
| `the account is no administrator of` | The account has the Admin role, through the repository, a team or the organization, or it owns the repository | Lower it to Write. For a repository that the account owns, the container can't be used: move it to an organization |
| `the default branch requires a pull request` | No ruleset requires one. Classic branch protection does not count, because the account can't read it | Add a ruleset, see below |
| `no VS Code or SSH forwarding variables` or `no VS Code forwarding sockets` | VS Code is or was attached to the container, or **Reopen in Container** was used | Close that VS Code window, run with `-Rebuild` and use a terminal only |
| `no Azure context, SSH keys or host-only files` | Someone signed in to Azure or added an SSH key in the container, or a host-only path is in the clone | Find out which, see below |

| Line after `WARN` | Fix |
| ----------------- | --- |
| `the default branch needs no approval` | Require at least one approval in the ruleset |
| `the token expires in` | Create a new token, sign out and run the start script again |

**A ruleset for the default branch.** The skill `setup-issue-workflow` of the plugin `kite-workflow` can add it after the
user approves, with merge protection. Without that plugin, the user adds a ruleset under the settings of the repository
that targets the default branch and requires a pull request with one approval. When GitHub does not offer rulesets for
the repository, say that the container can't be used with it.

**Credentials that don't belong in the container.** When the wrong account or token, or an Azure sign-in or SSH key, was
in the container, the agent could read it. Tell the user to revoke it, not only to remove it.

## 4. Give the commands

Give only the commands for the causes that apply, one step at a time when the result decides the next one. Say for each
what it shows or changes, and warn before one that removes something.

The label of the container is the value of `$label` in `Start-AgentContainer.ps1`:

```powershell
$id = docker ps -aq --filter label=kite-agent=<slug>
docker start $id
```

| To find out | Command |
| ----------- | ------- |
| Which accounts are signed in (the token is masked) | `docker exec $id gh auth status` |
| Sign out, one account at a time | `docker exec -it $id gh auth logout --hostname github.com` |
| Which rules apply to the default branch | `gh api "repos/<owner>/<name>/rules/branches/<branch>"` |
| Whether there is an SSH key | `docker exec $id ls -A /home/vscode/.ssh` |
| Whether there is an Azure sign-in (prints a count only) | `docker exec $id grep -c Account /home/vscode/.Azure/AzureRmContext.json` |
| Whether a host-only path is there | `docker exec $id ls -d /workspaces/<repository>/<path>` |

Never ask for a command that prints a token, the whole environment or the content of a credential file.

`-Rebuild` replaces the container and keeps the volumes, so the clone and the sign-ins stay. It does not remove a file
from the clone. For a host-only path there, ask how it got there: committed in the repository, or made in the container.

## 5. Fix the files

Most causes are outside the repository: Docker, the token, the role or the ruleset. The user fixes those.

When a file in `.devcontainer/agent` is wrong, show the change and what it lets the agent reach or run, and ask whether to
open a pull request. **The request to troubleshoot is not the approval.** Wait for a clear yes, create a branch following
the rules of the repository and leave the merge to the user.

Do not change a check, or the list of host-only paths, to make a check pass. When a check itself seems wrong, say why and
offer to report it in an issue of `msckite/az-platform-kite-agent`.

## 6. Hand over

Tell the user the cause, what you are not sure of, and to run the start script again, with `-Rebuild` after a change in
the folder. They paste the new output when something still fails.
