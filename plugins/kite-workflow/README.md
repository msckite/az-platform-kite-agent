# MSCKite™ Workflow

`kite-workflow` is a Claude Code plugin that lets an agent work on a GitHub issue from approval to merged pull request, and
sync the issue labels of a repository.
**AI supports, humans decide:** a human approves the start and the merge, and the agent does the work in between.

## Install

You need [Git](https://git-scm.com/) and the [GitHub CLI](https://cli.github.com/), signed in with `gh auth login`.

**In VS Code**, in the Claude Code panel:

1. Type `/plugin` on its own and press Enter. The panel does not run the longer `/plugin ...` commands.
2. On the **Marketplaces** tab, add `msckite/az-platform-kite-agent`.
3. On the **Plugins** tab, search for `kite-workflow` and select **Install**.
4. Choose **Install for you** to use it in all your repositories, or **Install locally** for this repository only.

**In a terminal**:

```bash
claude plugin marketplace add msckite/az-platform-kite-agent
claude plugin install kite-workflow@msckite
```

This installs it for all your repositories. Add `--scope local` for this repository only. Start a new Claude Code session afterwards.

## Use

Ask Claude to work on an issue, or start the skill yourself:

```text
/kite-workflow:work-on-issue 12
```

| Skill&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp; | What it does |
| ----- | ------------ |
| `work-on-issue` | Checks the approval, pushes a branch, does the work, tests it, opens the pull request and requests the review. After your merge it cleans up and tests again. It comments on the issue when it starts, when the pull request is in review and when it is done. |
| `sync-labels` | Compares the issue labels of your repository with a label file, shows what would change and syncs them after your approval. Needs [PowerShell 7.2](https://learn.microsoft.com/powershell/scripting/install/installing-powershell) or later. |

To sync the labels, ask Claude to do it or type:

```text
/kite-workflow:sync-labels
```

It uses a [default label set](./skills/sync-labels/assets/github-labels.jsonc). To use your own set, copy that file to
`.github/github-labels.jsonc` in your repository, change it and merge it to the default branch.

## What you decide

- **The start.** The agent only starts when the issue has your approval label, such as `approved`. Without such a label in the
  repository, it asks you for a go in the chat.
- **Every label change.** The agent shows a preview first and changes only what you approve. It deletes a label only when you ask for
  that label.
- **The merge.** The agent never approves or merges a pull request.

The rules in your repository's `AGENTS.md`, `CLAUDE.md` or `CONTRIBUTING.md` go before the rules of this plugin.

> [!IMPORTANT]
> The plugin gives instructions to the agent. It does not enforce them. Protect your default branch with a
> [ruleset](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)
> that requires a pull request and an approval.

The agent uses the GitHub login that is active. If that is your own login, you can't approve the pull requests it opens. To
avoid that, let the agent work as a GitHub App, see
[GitHub App setup](https://github.com/msckite/az-platform-kite-agent/blob/main/docs/contributors/github-app-setup.md).

## Update

Automatic updates are off by default. Turn them on under **Marketplaces** in `/plugin`, or update by hand in a terminal and start a
new session:

```bash
claude plugin marketplace update msckite
claude plugin update kite-workflow@msckite
```
