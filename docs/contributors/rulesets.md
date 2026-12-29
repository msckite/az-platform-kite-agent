<!-- omit from toc -->
# Rulesets

Rulesets are how GitHub enforces the [human-in-the-loop process](./process.md). The agent has its own identity (see
[agent-identity.md](./agent-identity.md)) and is **not** on any bypass list, so it can only do what the rulesets allow.

<!-- omit from toc -->
## Table of Contents

- [The two rulesets](#the-two-rulesets)
- [Why the agent needs no bypass](#why-the-agent-needs-no-bypass)
- [Machine accounts](#machine-accounts)
- [GitHub Team plan notes](#github-team-plan-notes)
- [Create the rulesets](#create-the-rulesets)
- [Smoke test](#smoke-test)

## The two rulesets

| Ruleset | Applies to | Rules | Bypass |
| ------- | ---------- | ----- | ------ |
| `protect-non-agent-branches` | All branches except `agent/**` | Pull request required, 1 approval, the commit status `human-approval`, stale reviews dismissed on push, review threads resolved, **squash merge only** | Repository admins, through a pull request only |
| `protect-default-branch` | The default branch (`main`) | Block deletion, block force-push | None |

The definitions are in [plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets](../../plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets):

- [protect-non-agent-branches.json](../../plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets/protect-non-agent-branches.json)
- [protect-default-branch.json](../../plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets/protect-default-branch.json)

## Why the agent needs no bypass

- Every branch except `agent/**` requires a pull request, so the agent cannot push to `main` or any other protected branch.
- The agent can push to `agent/**`, which is where it works.
- The App has Pull requests write, which also allows reviews, and GitHub counts an approval by the App toward the required
  approvals. Permissions cannot stop the agent from approving, and a code owner review does not help either (tested in
  [issue #18](https://github.com/msckite/az-platform-kite-agent/issues/18)). The ruleset therefore also requires the commit status
  `human-approval` ([human-approval.yaml](../../.github/workflows/human-approval.yaml)), which passes only with an approval from
  a human with write access. Together with the agent rule not to approve, **nobody can merge their own work unreviewed**
  (except an admin who deliberately uses the bypass).
- A machine account such as `msckite-agent` is a user for GitHub, not a bot. The workflow therefore ignores the logins in
  `agentLogins` of `.github/kite-workflow.json`, see [Machine accounts](#machine-accounts).
- It is a commit status, not the result of the workflow job: a commit status keeps one state per commit, so a failure from before
  the approval cannot keep blocking the pull request (a failed check run with the same name did, see issue #18).
- The status is set when a review is submitted or dismissed. Before the first review, and after every new commit, it is missing and
  GitHub shows the check as expected. That blocks the merge as well.
- Pull requests from forks probably need the admin bypass: their workflow token is read-only, so it cannot set the status.
- Limits: anything with a token that may write commit statuses could fake it (the App has no such permission), and for review
  events the workflow runs from the merge commit of the pull request, so a pull request could change it. A human therefore merges every
  pull request that changes a workflow, and sees that diff. The agent may merge other pull requests after the approval, see
  [Merge after the approval](./process.md#merge-after-the-approval).
- Never add a bot or an App to a bypass list.
- Pull requests opened with the default `GITHUB_TOKEN` do not trigger other workflows. Use the GitHub App identity for the agent
  instead, see [github-app-setup.md](./github-app-setup.md).

> [!NOTE]
> A single human cannot approve their own pull request. While a human opens the pull requests (before the GitHub App exists),
> the admin bypass through a pull request is used. Once the bot opens the pull requests, the human approves them normally.

## Machine accounts

Every repository that uses the `human-approval` workflow lists the machine accounts of its agents in
`.github/kite-workflow.json`, with the [schema](../../schemas/kite-workflow.schema.json):

```json
{
  "agentLogins": ["octo-agent"]
}
```

- The workflow reads the file from the **default branch**, never from the pull request, and compares logins without regard to
  case. A change takes effect after its merge, for the reviews that are submitted from then on.
- An empty list is valid, for a repository where no agent uses a machine account.
- Without the file, or with an invalid one, the status is `failure` and every merge is blocked. An administrator can still
  bypass through a pull request.
- The App of the agent can change this file, unlike the workflow. A human therefore merges every pull request that changes it.

To move from a workflow with the list inside (an `agents` constant), in this order:

1. Add `.github/kite-workflow.json` with those logins through a pull request and merge it.
2. Replace `.github/workflows/human-approval.yaml` with the
   [current one](../../plugins/kite-workflow/skills/setup-issue-workflow/assets/human-approval.yaml) through a second pull
   request. The old workflow keeps working until then.

## GitHub Team plan notes

- Rulesets are available on the **Team** plan for a single repository. Rulesets that span an organization require **Enterprise**,
  so apply these two to every repository.
- GitHub shows only **Active** and **Disabled** enforcement. There is no evaluate mode to dry-run a ruleset.
- Check the current plan limits in the [GitHub documentation](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets)
  before relying on a feature that is not used here, such as push rulesets.

## Create the rulesets

In another repository, ask the agent to set up the issue workflow with merge protection. The skill `setup-issue-workflow` of the plugin
[`kite-workflow`](../../plugins/kite-workflow/README.md) adds the workflow first and then these rulesets, after your approval.

To do it by hand, run these from the repository root, replacing the owner and repository. They need admin permission on the repository.

```powershell
$repo = 'msckite/az-platform-kite-agent'
gh api -X POST "repos/$repo/rulesets" --input ./plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets/protect-non-agent-branches.json
gh api -X POST "repos/$repo/rulesets" --input ./plugins/kite-workflow/skills/setup-issue-workflow/assets/rulesets/protect-default-branch.json
```

To change a ruleset, send the whole definition with `PUT repos/$repo/rulesets/<id>`. List the ids with
`gh api repos/$repo/rulesets --jq '.[] | "\(.id) \(.name)"'`.

> [!IMPORTANT]
> The bypass actor in `protect-non-agent-branches.json` is the repository admin role (`actor_id` 5). Do not add the GitHub App to
> any bypass list.

## Smoke test

After creating the rulesets, prove them with a throwaway clone:

```powershell
git switch -c scratch/ruleset-test
git commit --allow-empty -m "test: Ruleset check"
git push origin scratch/ruleset-test   # expect: rejected, pull request required
git push origin HEAD:agent/ruleset-test # expect: accepted
git push origin --delete agent/ruleset-test
```

The admin bypass works through a pull request only, so the first push is rejected for admins as well. Repeat the test as the bot
once the GitHub App exists. The last command cleans up the test branch.
