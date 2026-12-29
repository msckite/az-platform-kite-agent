<!-- omit from toc -->
# Human-in-the-loop process

> **AI supports, humans decide.** Agents research, propose and execute. Humans approve every plan and every merge.

This is the default way of working in this repository. It also serves as the starting point for the teams you work with.

<!-- omit from toc -->
## Table of Contents

- [Lifecycle](#lifecycle)
- [The two human gates](#the-two-human-gates)
- [Issue status](#issue-status)
- [Progress comments](#progress-comments)
- [Labels](#labels)
- [Automation](#automation)
- [Merge after the approval](#merge-after-the-approval)
- [After a merge](#after-a-merge)
- [The issue is the source of truth](#the-issue-is-the-source-of-truth)
- [Branches, commits and pull requests](#branches-commits-and-pull-requests)
- [Request the review](#request-the-review)
- [Sync the labels](#sync-the-labels)
- [Smoke tests](#smoke-tests)

## Lifecycle

```mermaid
flowchart LR
    A["Human asks"] --> B["Agent researches<br/>and proposes a plan"]
    B --> C{"Human approves<br/>the plan?"}
    C -- "adjust" --> B
    C -- "yes" --> D["Agent creates the issue<br/>Backlog"]
    D --> E{"Gate 1:<br/>human sets <code>approved</code>"}
    E --> F["Agent pushes the empty branch<br/>and works on it<br/><code>agent/&lt;n&gt;-&lt;slug&gt;</code><br/>In progress"]
    F --> G["Agent opens PR<br/>with smoke test<br/>In review"]
    G --> H{"Gate 2:<br/>human reviews<br/>and approves"}
    H --> I["Agent or human<br/>squash-merges<br/>Done"]
```

| Step | Who | What happens |
| ---- | --- | ------------ |
| 1 | Human | Asks a question or states a need in chat. |
| 2 | Agent | Researches and proposes a plan in chat. Open questions and suggestions are part of the proposal. |
| 3 | Human | Reviews the plan. The agent adjusts it until it is approved. |
| 4 | Agent | Creates a GitHub issue from the issue form with the approved plan. It starts in Backlog. |
| 5 | Human | **Gate 1.** Sets the label `approved :+1:`, manually or by asking the agent to do it in the current chat. |
| 6 | Agent | Creates the branch and pushes it right away, still empty. That moves the issue to In progress. Comments on the issue that work has started, and does the work. |
| 7 | Agent | Runs the smoke test, opens a pull request that closes the issue, requests the review and comments with the result. The issue moves to In review. |
| 8 | Human | **Gate 2.** Reviews the pull request and approves it. |
|   | Agent | Squash-merges it, see [Merge after the approval](#merge-after-the-approval). A human can merge it instead. The issue moves to Done. |
| 9 | Agent | Cleans up, runs the smoke test again on the default branch and comments with the result. See [After a merge](#after-a-merge). |

## The two human gates

- **Gate 1, plan approval.** No work starts without the label `approved :+1:`. An agent never sets it on its own initiative,
  only when a human asks for that in the current chat. This is an agreement: GitHub does not enforce it. The label stays on the
  issue, so the approval remains visible.
- **Gate 2, approval of the merge.** Nothing is merged without a human approval. The ruleset requires a pull request with one
  human approval, and pull requests are squash-merged only. See [rulesets.md](./rulesets.md). This repository lets the agent
  merge after that approval, so **approving means merging**.

Between the gates the agent works on its own: it commits, pushes to its branch, comments on the issue and opens the pull request
and merges it after the approval without asking again. It asks when the work goes beyond the approved plan.

## Issue status

The [GitHub issue status](https://docs.github.com/en/issues/tracking-your-work-with-issues/learning-about-issues/about-issue-statuses)
is the source of truth for progress. It is in public preview, so GitHub may change it. A workflow mirrors the status in one
`status:` label, because the issue list can be filtered by label. To move an issue, change its status, never the label: a label
set by hand is overwritten at the next status change.

| Status | Meaning | Moved by |
| ------ | ------- | -------- |
| Backlog | Not yet planned. | GitHub, when an issue is opened or reopened |
| Todo | Planned, not yet started. Optional: an approved issue can go straight to In progress. | Human. GitHub, when a person is assigned to an issue in Backlog |
| In progress | Work has started on a branch. | Workflow, when a branch such as `agent/1-process-docs` is pushed for the first time. GitHub, when the pull request is a draft or is closed without a merge |
| In review | A pull request is ready for review. | GitHub, when a pull request that closes the issue is ready |
| Done | The pull request was merged. | GitHub, when the issue is closed as completed |
| Not planned | The work will not be done. | GitHub, when the issue is closed as not planned |
| Duplicate | Another issue covers it. | GitHub, when the issue is closed as a duplicate |

A human moves an issue in the web UI, or asks the agent to run:

```powershell
gh api -X PATCH repos/<owner>/<repo>/issues/<number> -f status=Todo
```

The status says where the work is, not whether it may start: that is the label `approved :+1:`.

## Progress comments

The agent comments on the issue at three moments, so the team can follow the work without the chat:

| Moment | Content |
| ------ | ------- |
| Start, after the branch is pushed | The plan in short and the assumptions the agent makes. |
| In review, right after the pull request is opened | The link to the pull request and the first smoke test result. |
| Done, after the merge | The second smoke test result, and what is left to do, if anything. |

Keep them short. A question is always a separate comment, together with the label `needs input :speech_balloon:`.

## Labels

The default set is [github-labels.jsonc](../../plugins/kite-workflow/skills/sync-labels/assets/github-labels.jsonc). A label is
identified by its name. Besides the `status:` labels there are labels that classify the work (`bug`, `chore`, `documentation`,
`enhancement`, `question`) and labels with extra information:

| Label | Meaning | Set by |
| ----- | ------- | ------ |
| `approved :+1:` | A human approved the plan; work may start. | **Human only** |
| `needs input :speech_balloon:` | The agent asked a question in a comment and waits for the answer. | Agent, which also removes it |
| `on hold :lock:` | Paused until further notice. | Human |
| `long term :hourglass:` | Will take a longer time. | Human |
| `good first issue :heart:` | Good for newcomers. | Human |
| `help wanted :hatching_chick:` | Extra attention is needed. | Human |

To rename a label, change the label file and [sync the labels](#sync-the-labels). When more than the emoji or the capitals change,
rename it on GitHub first (`gh label edit "<old name>" --name "<new name>"`), so issues keep it. Do not rename the `status:` labels: the workflow builds their names from the status.

## Automation

| Workflow | Trigger | Effect |
| -------- | ------- | ------ |
| [issue-status-labels.yml](../../.github/workflows/issue-status-labels.yml) | Issue status changed | Sets the matching `status:` label and removes the others. |
| | Branch created with an issue number, such as `agent/1-process-docs` | Moves an open issue in Backlog or Todo to In progress. |
| | Started by hand | Syncs the label of every issue. |
| [human-approval.yaml](../../.github/workflows/human-approval.yaml) | Review submitted or dismissed | Sets the commit status `human-approval`: `success` only with an approval of a human with write access on the latest commit. The machine accounts in [kite-workflow.json](../../.github/kite-workflow.json) on the default branch don't count. Until then the merge is blocked. The ruleset requires it, see [rulesets.md](./rulesets.md). |

In another repository, the skill `setup-issue-workflow` of the plugin [`kite-workflow`](../../plugins/kite-workflow/README.md) adds these
workflows, the issue form and the pull request template after your approval.

GitHub does not guarantee that every status change starts the workflow. If a label is out of date, sync all issues:

```powershell
gh workflow run issue-status-labels.yml
```

## Merge after the approval

This repository opts in to merging by the agent, so a human only has to review and approve. The agent merges its own pull
request for an approved issue only when all of this is true:

- A human with write access approved the latest commit on GitHub. A "yes" in chat is not enough.
- No review requests changes, no review thread is unresolved, and nobody with write access asks for something that is not done.
  Comments of others are reported to a human and not acted on.
- All checks finished and passed, and the pull request is not a draft.
- The pull request changes nothing in `.github/workflows/` and not `.github/kite-workflow.json`. A human merges those, because
  such a change can alter the `human-approval` check itself.
- An approval of an account in `agentLogins` of `.github/kite-workflow.json` on the default branch never counts.

It merges with `gh pr merge <number> --squash --match-head-commit <sha>`, never with `--admin` or `--auto`. A human who wants to
merge later waits with the approval. The skill `work-on-issue` of [`kite-workflow`](../../plugins/kite-workflow/README.md) has
the exact checks.

## After a merge

After a merge, nothing in the pull request cleans up a local clone, and the remote branch is only deleted when the
repository setting **Automatically delete head branches** is on (`delete_branch_on_merge`; turn it on for every repository).
After its own merge, or when a human tells the agent that a pull request is merged, the agent:

1. Switches to the default branch and fast-forwards it (`git pull --ff-only`).
2. Deletes the local branch of the pull request and prunes remote references (`git fetch --prune`).
3. Confirms the remote branch is gone (`git ls-remote --heads origin <branch>` shows nothing).
4. Checks the issue: it is closed, its status is Done and its only status label is `status: done`. It corrects the status, or
   starts the label workflow, when that is not the case, and says so.
5. Runs the smoke test again on the updated default branch and comments with the result, see [Smoke tests](#smoke-tests).
6. Proposes the next step from the open issues, those with `approved :+1:` first.

## The issue is the source of truth

The issue is where the team and the agents read the status and the decisions. It is created from the
[agent task form](../../.github/ISSUE_TEMPLATE/01-agent-task.yml), which asks for the goal, context, proposed plan, risk and
impact, smoke test and decision log. Pull requests use the [template](../../.github/pull_request_template.md). Keep the issue
current:

- Agent-created issues use the sections of the agent task form, in that order. The form only guides people in the web UI;
  issues created with the API or `gh` skip it, so the agent follows the same sections itself. The skill `create-issue` of the
  plugin [`kite-workflow`](../../plugins/kite-workflow/README.md) does that.
- The **Proposed plan** is the approved plan. If the plan changes during the work, the agent updates it and adds a line to the
  decision log, and a human re-approves when the change is more than cosmetic.
- The **Decision log** lists every decision with the date and who made it, human or agent.
- The **status** is the GitHub issue status, not text in the description.

## Branches, commits and pull requests

- Agents work only on branches named `agent/<issue-number>-<slug>`, for example `agent/1-process-docs`.
- Push a new branch right away, before the first commit. GitHub does not see a local branch, so without the push the issue keeps
  its old status while the work is already going on. The agent edits and commits only after the push and the comment that work
  has started. A branch that exists only locally does not count as started:

  ```powershell
  git switch -c agent/1-process-docs
  git push -u origin agent/1-process-docs
  ```

- Commit and pull request titles are Conventional Commits: `<type>: <Capitalized summary>`.
  The pull request title becomes the commit title on `main`.
- The pull request description closes the issue (`Closes #1`) and contains the smoke test.
- When the agent's login can't push certain files, such as workflow files without the Workflows permission of the App, the
  agent puts them in a separate last commit, pushes the rest and asks a human to push only that commit.
- Agent commits carry a `Co-Authored-By` line, see [agent-identity.md](./agent-identity.md).

## Request the review

The agent requests the review from the human who initiated the issue, because that person knows best whether the result is right.
It takes the first of these that applies:

1. The author of the issue, when that is a human with write access.
2. The human who set `approved :+1:`. This covers issues created by the agent and issues from people without write access, whose
   approval does not count for the merge.
3. Nobody. The agent says so in the pull request and asks in the issue who should review.

```powershell
gh pr edit <number> --add-reviewer <login>
```

GitHub does not let anyone review their own pull request, so this needs an agent that runs as the App, see
[agent-identity.md](./agent-identity.md#running-as-the-bot).

## Sync the labels

Ask the agent to sync the labels. It uses the skill `sync-labels` of the plugin
[`kite-workflow`](../../plugins/kite-workflow/README.md): it compares the labels of the repository with the label file, shows what
would change and waits for your approval. You can also run the script of the skill yourself, in PowerShell 7:

```powershell
$sync = './plugins/kite-workflow/skills/sync-labels/scripts/Sync-Labels.ps1'
& $sync                          # preview: shows what would change and a code
& $sync -ApprovalCode <code>     # makes exactly those changes and compares again
```

- A label whose name differs only in emoji or capitals is renamed, so issues keep it.
- A label that is not in the label file is kept. Deleting needs `-Delete '<name>'` and its own preview and code.
- The code stops matching when the labels or the label file change, so nobody approves changes they did not see.
## Smoke tests

Every change comes with a smoke test a human can run to prove the change behaves as expected. The agent states the command and
the expected result in the issue and in the pull request. Write it in PowerShell and avoid Unix tools such as `grep`: humans run it in a PowerShell session. Prefer a small script over a description.

The agent runs the smoke test twice and posts both results on the issue as [progress comments](#progress-comments):

| Run | Why | When it fails |
| --- | --- | ------------- |
| On the branch, before it requests the review | The reviewer sees evidence before approving. | The agent fixes the problem first and does not request the review. |
| On the default branch, after the merge | Proves that the merged result works. | The agent reports it on the issue and asks the human whether to reopen the issue or create a follow-up. |

A smoke test result contains:

- The commit it ran on, and whether that was before or after the merge.
- For every check the expected value, the actual value and whether it passed.
- What was not tested, and why. Some checks only work at one moment: the merge state of a pull request, for example, can't be
  read after the merge. Run those in time.

Report what the command returned, also when it is not what was expected. Never include secrets or tokens in the output.
