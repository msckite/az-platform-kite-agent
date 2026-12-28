<!-- omit from toc -->
# Azure Platform Kite Agent - Plugins

By **MSCKite™**  
_Lighter Work. Higher Impact._

> [!IMPORTANT]
> This repository is under construction and intended primarily for personal use.

## What's this repo about?

Two things in one repository:

1. **Claude Code plugins**, see [the plugins](#plugins). The Kite Agent is the plugin that knows the
   [`MSCKite.Azure.Platform`](https://www.powershellgallery.com/packages/MSCKite.Azure.Platform) PowerShell module, its goals,
   principles and governance, so people can start their own platform projects smoothly.
2. **A human-in-the-loop way of working** with coding agents (Claude Code first, GitHub Copilot later), built on
   GitHub issues, labels, branches and pull requests.

> **AI supports, humans decide.** Agents research, propose and execute; humans approve every plan and every merge.

See [AGENTS.md](./AGENTS.md) for the rules agents follow here.

## Plugins

| Plugin&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; | Version&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; | What it does | Install&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; |
| ------ | ------- | ------------ | ------- |
| [`kite-workflow`](./plugins/kite-workflow/README.md) | [![kite-workflow version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-workflow%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./plugins/kite-workflow/.claude-plugin/plugin.json) | Creates GitHub issues with a plan you agreed on and works on them from approval to merged pull request, with progress and test evidence in the issue. Sets up the issue workflow and the labels in a repository after your approval. For any GitHub repository. | [Install steps](./plugins/kite-workflow/README.md#install) |
| [`kite-agent`](./plugins/kite-agent/README.md) | [![kite-agent version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-agent%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./plugins/kite-agent/.claude-plugin/plugin.json) | Helps you start and upgrade an Azure platform project with the `MSCKite.Azure.Platform` module: checks what you need, explains the choices, changes the config and previews the result. You apply it yourself. | [Install steps](./plugins/kite-agent/README.md#install) |
| [`kite-container`](./plugins/kite-container/README.md) | [![kite-container version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-container%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./plugins/kite-container/.claude-plugin/plugin.json) | Gives a repository its own dev container for the `msckite-agent` machine account, with one command to start a Claude Code session in it after the isolation checks pass. | [Install steps](./plugins/kite-container/README.md#install) |

The plugins come from the marketplace `msckite/az-platform-kite-agent`, which you add once before you install the first one.

## Status

| Area | State |
| ---- | ----- |
| Repository foundation | Done |
| Label set | Done |
| Rulesets | Done, see [rulesets](./docs/contributors/rulesets.md) |
| Process, GitHub App and agent identity guides | Done, see [process](./docs/contributors/process.md), [GitHub App setup](./docs/contributors/github-app-setup.md) and [agent identity](./docs/contributors/agent-identity.md) |
| Issue status labels | Done, see [process](./docs/contributors/process.md#automation) |
| Agent token script (run as the GitHub App) | Done, see [GitHub App setup](./docs/contributors/github-app-setup.md#let-claude-code-use-the-app) |
| Issue form and pull request template | Done, see [process](./docs/contributors/process.md#the-issue-is-the-source-of-truth) |
| Label sync (skill `sync-labels`) | Done, see [process](./docs/contributors/process.md#sync-the-labels) |
| Issue workflow setup (skill `setup-issue-workflow`) | Done, see [the plugin README](./plugins/kite-workflow/README.md#set-up-the-issue-workflow) |
| Plugin `kite-workflow` | First version, see [its README](./plugins/kite-workflow/README.md) |
| Plugin `kite-agent` | First version, see [its README](./plugins/kite-agent/README.md) |
| Plugin `kite-container` | Set up, change, upgrade, troubleshoot and remove an agent container, see [its README](./plugins/kite-container/README.md) |

## License

See [LICENSE.md](./LICENSE.md).
