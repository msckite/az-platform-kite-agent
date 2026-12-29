# MSCKite™ Agent Container

[![kite-container version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-container%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./.claude-plugin/plugin.json)

`kite-container` is a Claude Code plugin that gives a repository its own dev container for your own GitHub
machine account, and one command to start a Claude Code session in it. The agent in the container works on a clone, with its
own sign-ins, and can't reach yours. **AI supports, humans decide:** you approve the files, create the token and merge the
agent's pull requests.

Only a machine account is supported, not the GitHub App. You create the account and control its tokens and access. The
repository has to belong to an organization that the account is a member of. A repository of a personal account does not
work, also not one of the machine account itself. Each repository gets its own container and volumes.

## Before you start

| You need | Why |
| -------- | --- |
| [Docker Desktop](https://docs.docker.com/desktop/), on Windows with WSL 2 | To run the container. |
| The dev container CLI: `npm install -g @devcontainers/cli` | To create the container. |
| [PowerShell 7.2](https://learn.microsoft.com/powershell/scripting/install/installing-powershell) or later, Git and the GitHub CLI | The skill and the start script use them. |
| Administrator of the repository | To give the machine account the Write role and to protect the default branch. |
| A GitHub [machine account](./skills/setup-agent-container/assets/README.md#the-machine-account) that is a member of the organization | The agent signs in with its fine-grained token. |

## Install

**In VS Code**, type `/plugin`, add the marketplace `msckite/az-platform-kite-agent` and install `kite-container`.

**In a terminal**:

```bash
claude plugin marketplace add msckite/az-platform-kite-agent
claude plugin install kite-container@msckite
```

Start a new Claude Code session afterwards.

## Use

Open your repository and ask Claude to set up an agent container, or type:

```text
/kite-container:setup-agent-container
```

| Step | Who | What happens |
| ---- | --- | ------------ |
| 1. Inspect | Agent | Looks at the tools, the dependencies and the local files of the repository, and checks your machine account. |
| 2. Propose | Agent | Proposes the base image, the features and the restore commands. |
| 3. Approve | You | You see every file and say whether it goes in a pull request. |
| 4. Merge | You | You review and merge the pull request. |
| 5. Prepare | You | You give the machine account access to the repository and create its token. |
| 6. Start | You | You run `./.devcontainer/agent/Start-AgentContainer.ps1`. |

The added `.devcontainer/agent/README.md` explains the account, the token permissions, stopping, rebuilding and the limits.

## What the start script does

It starts the container, asks you once to sign in to `gh` with the token, clones the repository, updates the plugin
[`kite-workflow`](../kite-workflow/README.md) and runs the isolation test. Claude Code opens only when every check passes: the
right account and token, write but no administrator access, a default branch that requires a pull request, and nothing from
your own machine.

## Change

To add or remove a feature, restore command or host-only path, or to switch the base image, ask Claude to change the
agent container, or type:

```text
/kite-container:change-agent-container
```

The skill shows what the change lets the agent reach or run and opens a pull request after you approve. It changes only
the affected places, so your own changes and the version of the files stay. A change of features also refreshes
`devcontainer-lock.json` and keeps the other pins. It adds no mounts or secrets and removes no isolation check. After
the merge, run the start script with `-Rebuild`.

## Troubleshoot

When the container does not start or an isolation check fails, paste the output of the start script and ask Claude why, or
type:

```text
/kite-container:troubleshoot-agent-container
```

The skill names the likely cause of each failure and gives you the commands to run. Leave tokens and other private text
out of what you paste. It runs nothing in the container and weakens no check. A fix in the container files goes through a
pull request that you approve first.

## Remove

To remove the agent container of a repository, ask Claude to remove it, or type:

```text
/kite-container:remove-agent-container
```

The skill opens a pull request that deletes `.devcontainer/agent` and its line in `.gitattributes`, after you approve. It
removes nothing in Docker or on GitHub: it gives you the commands for the container, volumes and image, and lists the
token and the repository access to revoke. Deleting the volumes permanently loses work that the agent did not push.

## Update

```bash
claude plugin marketplace update msckite
claude plugin update kite-container@msckite
```

An update does not change containers that are already in a repository. To upgrade one, ask Claude to upgrade the agent
container, or type:

```text
/kite-container:upgrade-agent-container
```

The skill keeps the machine account, base image, features, restore commands and host-only paths of the repository, shows what changes and
opens a pull request after you approve. Files that record their version also keep your own changes. For files from
version 0.1.0, which record none, the skill asks about every difference. After the merge, run the start script with
`-Rebuild`.
