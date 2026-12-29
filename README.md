<!-- omit from toc -->
# Azure Platform Kite Agent - Plugins

[![github-issues](https://img.shields.io/github/issues/msckite/az-platform-kite-agent?logo=github)](https://github.com/msckite/az-platform-kite-agent/issues)

<br>

<p><img src=".assets/msckite-logo-xsmall.png" alt="Logo" width="auto" height="120"></p>

By **MSCKite™**  
_Lighter Work. Higher Impact._

<br>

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
| [`kite-container`](./plugins/kite-container/README.md) | [![kite-container version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-container%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./plugins/kite-container/.claude-plugin/plugin.json) | Gives a repository its own dev container for your own GitHub machine account, with one command to start a Claude Code session in it after the isolation checks pass. | [Install steps](./plugins/kite-container/README.md#install) |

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

Copyright (c) 2026 Martin Swinkels

All Rights Reserved

See [LICENSE.md](./LICENSE.md).

<!-- omit from toc -->
## Disclaimer

This repository is provided "**as is**" and is subject to **limited support**. While reasonable efforts
have been made to ensure its usefulness, there are **no warranties or guarantees** regarding accuracy,
reliability, security, or ongoing maintenance. By using this code, you acknowledge and agree that you
do so at your own risk. It is your responsibility to validate, test, and ensure suitability for your specific
use case, particularly in production environments. We welcome community contributions and feedback to improve
the project; however, official support will be limited.

<!-- omit from toc -->
## Liability

Under no circumstances shall the authors, contributors, or affiliated organizations be held liable for
any direct, indirect, incidental, or consequential damages arising from the use of this repository, including
but not limited to loss of data, business interruption, or system failures.
Use of this code implies acceptance of these terms.

<!-- omit from toc -->
## Trademarks

This project may contain trademarks or logos for projects, products, or services. Authorized use of Microsoft
trademarks or logos is subject to and must follow
[Microsoft's Trademark & Brand Guidelines](https://www.microsoft.com/legal/intellectualproperty/trademarks/usage/general).
Use of Microsoft trademarks or logos in modified versions of this project must not cause confusion or imply Microsoft
sponsorship. Any use of third-party trademarks or logos are subject to those third-party's policies.
Claude and Claude Code are trademarks of Anthropic.

<br>

<p><img src=".assets/msckite-line-xsmall.png" alt="Logo" width="auto" height="auto"></p>

**MSCKite™**  
_Lighter Work. Higher Impact._
