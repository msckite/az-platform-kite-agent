# MSCKite™ Kite Agent

[![kite-agent version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-agent%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./.claude-plugin/plugin.json)

`kite-agent` is a Claude Code plugin that helps you start and upgrade an Azure platform project with the
[`MSCKite.Azure.Platform`](https://www.powershellgallery.com/packages/MSCKite.Azure.Platform) PowerShell module. It takes you from an
empty repository to a config you understand and a preview of what it creates, and later to a newer version of the module.
**AI supports, humans decide:** the agent prepares everything, and you run the command that creates the resources.

## Before you start

| You need | Why |
| -------- | --- |
| [PowerShell 7.4](https://learn.microsoft.com/powershell/scripting/install/installing-powershell) or later, [Git](https://git-scm.com/) and the [GitHub CLI](https://cli.github.com/) | The agent and the module use them. |
| GitHub Pro, Team or Enterprise, only for a private repository | The module creates GitHub environments, and a private repository has those only on a paid plan. |
| Administrator of the GitHub repository | To create the GitHub environments. |
| Owner of the Azure subscriptions, or Contributor with User Access Administrator | To create resource groups and assign roles. |
| Permission to create security groups in Entra ID | To create the groups for developers, administrators and stakeholders. |

The agent checks most of this for you. It installs the module only after your approval.

## Install

**In VS Code**, in the Claude Code panel:

1. Type `/plugin` on its own and press Enter. The panel does not run the longer `/plugin ...` commands.
2. On the **Marketplaces** tab, add `msckite/az-platform-kite-agent`. Skip this when you already have it.
3. On the **Plugins** tab, search for `kite-agent` and select **Install**.
4. Choose **Install for you** to use it in all your repositories, or **Install locally** for this repository only.

**In a terminal**:

```bash
claude plugin marketplace add msckite/az-platform-kite-agent
claude plugin install kite-agent@msckite
```

Start a new Claude Code session afterwards.

## Use

Open your repository, tell Claude that you want to start a platform project, or type:

```text
/kite-agent:start-platform-project A webshop with a test and a production environment
```

| Step | Who | What happens |
| ---- | --- | ------------ |
| 1. Check | Agent | Checks the module, your sign-ins, the GitHub plan and what is already there. |
| 2. Choose | You | You pick the path to production, the subscriptions and the names. The agent explains and recommends. |
| 3. Create the config | Agent | Creates the config files on a branch and fills in your answers. |
| 4. Preview | Agent | Runs `Set-Platform -WhatIf` and explains what it would create, starting with the powerful roles. |
| 5. Apply | You | You merge the pull request with the config and run `Set-Platform`. |
| 6. Check the result | Agent | Compares the result with the config, and offers the GitHub Actions workflows. |

You can stop after any step and continue later in a new session.

## Upgrade

To move your project to a newer version of the module, ask Claude to upgrade Kite, or type:

```text
/kite-agent:upgrade-platform-project
```

| Step | Who | What happens |
| ---- | --- | ------------ |
| 1. Check | Agent | Compares your pinned version with the newest release. It installs a missing module version only after your approval. |
| 2. Explain | Agent | Reads the upgrade guides and release notes in between, and says what they mean for your files. |
| 3. Baseline | Agent | Previews your platform with the old version. |
| 4. Change | Agent | Updates the pin, the config and the workflows on a branch, and keeps your own changes. |
| 5. Compare | Agent | Previews with the new version and explains the differences, starting with the roles. |
| 6. Apply | You | You merge the pull request. With platform workflows that applies the platform, otherwise you run `Set-Platform`. |
| 7. Check the result | Agent | Previews once more and reports what is left. |

It upgrades the files of Kite, not your Bicep or application code.

## What you decide

- **Every choice and name.** The agent recommends, you decide.
- **Creating and changing resources.** The agent only runs previews. You run `Set-Platform` yourself, or merge the pull request that
  lets your pipeline do it, because it changes access rights in Azure and Entra ID.
- **Tokens and permissions.** You create and store them yourself. Never paste a token in the chat.
- **Pull requests.** The agent asks before it opens one, and never merges it.

> [!IMPORTANT]
> The plugin gives instructions to the agent. It does not enforce them. The agent uses your own sign-ins, so read a command before you
> approve it.

The agent reads the documentation of the module version you use, and for an upgrade the
[upgrade path](https://github.com/msckite/az-platform-kite/blob/main/docs/consumers/upgrade-path/README.md) of the module.

To work with GitHub issues and approvals as well, add the plugin [`kite-workflow`](../kite-workflow/README.md).

## Update

Automatic updates are off by default. Turn them on under **Marketplaces** in `/plugin`, or update by hand in a terminal and start a
new session:

```bash
claude plugin marketplace update msckite
claude plugin update kite-agent@msckite
```
