# MSCKite™ Workflow

[![kite-workflow version](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fraw.githubusercontent.com%2Fmsckite%2Faz-platform-kite-agent%2Fmain%2Fplugins%2Fkite-workflow%2F.claude-plugin%2Fplugin.json&query=%24.version&label=version&prefix=v)](./.claude-plugin/plugin.json)

`kite-workflow` is a Claude Code plugin that lets an agent write a GitHub issue with you and work on it from approval to merged
pull request. It also sets up the issue workflow and the labels in a repository.
**AI supports, humans decide:** a human approves the start and the merge, and the agent does the work in between. If you opt in,
the agent also merges the pull request after your approval.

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

## Set up the issue workflow

Do this once for every repository, also for a new one. Ask Claude to set up the issue workflow or type:

```text
/kite-workflow:setup-issue-workflow
```

1. Claude shows what is missing, and opens a pull request with the files after your approval. You need to be an administrator of
   the repository.
2. Review and merge the pull request.
3. Tell Claude that you merged it. It then offers to sync the labels.

| File | What it is for |
| ---- | -------------- |
| `.github/workflows/issue-status-labels.yml` | Mirrors the issue status in a `status:` label and moves an issue to In progress when its branch is pushed. |
| `.github/ISSUE_TEMPLATE/01-agent-task.yml` | Issue form for a goal, a plan and a smoke test. |
| `.github/pull_request_template.md` | Pull request template with the smoke test and a checklist. |
| `.github/workflows/human-approval.yaml` | Only with merge protection: checks that a human approved the pull request. |
| `.github/kite-workflow.json` | Only with merge protection: lists the machine accounts of your agents, whose approval never counts. |

Claude asks which accounts those are. To change the list later, edit the file through a pull request:

```json
{
  "agentLogins": ["octo-agent"]
}
```

Files that you already have are never changed. Claude also offers to delete merged branches automatically and, if you ask for it, to
protect
your branches so that every merge needs the approval of a human. That applies to everyone, and only branches named `agent/**` still
accept a direct push.

## Use

Tell Claude what you need and ask for an issue, or start the skill yourself:

```text
/kite-workflow:create-issue Show the version number in the footer
```

Approve the issue, for example with the label `approved :+1:`. Then ask Claude to work on it, or type:

```text
/kite-workflow:work-on-issue 12
```

| Skill | What it does |
| ----- | ------------ |
| `create-issue` | Researches what you need, proposes a plan and creates the issue after you agree. It follows the issue form of your repository. |
| `work-on-issue` | Checks the approval, pushes a branch, does the work, tests it, opens the pull request and requests the review. If you opted in, it merges after your approval. After the merge it cleans up and tests again. It comments on the issue when it starts, when the pull request is in review and when it is done. |
| `setup-issue-workflow` | Adds the missing files through a pull request and offers the settings that the workflow needs, after your approval. Needs PowerShell 7.2 or later. |
| `sync-labels` | Compares the issue labels of your repository with a label file, shows what would change and syncs them after your approval. Needs [PowerShell 7.2](https://learn.microsoft.com/powershell/scripting/install/installing-powershell) or later. |

To sync the labels, ask Claude to do it or type:

```text
/kite-workflow:sync-labels
```

It uses a [default label set](./skills/sync-labels/assets/github-labels.jsonc). To use your own set, copy that file to
`.github/github-labels.jsonc` in your repository, change it and merge it to the default branch.

## What you decide

- **The plan.** The agent creates an issue only after you agree with the plan.
- **The start.** The agent only starts when the issue has your approval label, such as `approved`. Without such a label in the
  repository, it asks you for a go in the chat.
- **The setup.** The agent shows what is missing first and applies only the parts you approve.
- **Every label change.** The agent shows a preview first and changes only what you approve. It deletes a label only when you ask for
  that label.
- **The merge.** A human approves every merge. You merge the pull request yourself, unless you
  [opt in](#let-the-agent-merge). The agent never approves a pull request.

## Let the agent merge

With this you only review and approve, and don't have to wait for the checks. It is off by default. To turn it on for a
repository, add a sentence such as this to its `AGENTS.md`, `CLAUDE.md` or `CONTRIBUTING.md` on the default branch:

```markdown
The agent may squash-merge its own pull request after a human approved it on GitHub.
```

For one pull request, ask Claude in the chat to merge it after your approval.

The agent then merges only with an approval of a human on the latest commit, with all checks passed, no open review threads and
nothing left that someone with write access asked for. Pull requests that change `.github/workflows/` or
`.github/kite-workflow.json` stay with you. It watches for your
review for up to an hour while the session is open; after that, tell it that you approved.

**Approving then means merging.** If you want to merge later, approve later.

The rules in your repository's `AGENTS.md`, `CLAUDE.md` or `CONTRIBUTING.md` go before the rules of this plugin.

> [!IMPORTANT]
> The plugin gives instructions to the agent. It does not enforce them. Ask Claude to set up the issue workflow with merge protection, or
> protect your default branch with your own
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
