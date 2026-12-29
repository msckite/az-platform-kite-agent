# Agent instructions

This repository is the **MSCKite™ plugin marketplace** for Claude Code. It holds the `kite-workflow` plugin, the `kite-agent`
plugin, which helps people use the `MSCKite.Azure.Platform` PowerShell module, and the `kite-container` plugin, which gives a
repository its own agent container. It is also where we define the default
**human-in-the-loop (HITL)** way of working with coding agents. This file is the single, tool-neutral
source of rules. `CLAUDE.md` and other tool adapters point here.

> [!NOTE]
> The working process is in use and the `kite-workflow` plugin contains it. The `kite-agent` plugin has skills to start and to upgrade a platform project.
> The `kite-container` plugin has skills to set up, change, upgrade, troubleshoot and remove an agent container.

## Principles

- **AI supports, humans decide.** Agents research, propose and execute. Humans decide what is merged: they approve every pull
  request.
- **The GitHub issue is the single source of truth** for status and decisions. Record every decision there.
- **Least privilege.** Agents act under their own identity (a GitHub App), never with a human's privileges.
- **Everything is in English**: issues, documentation, commit messages and agent output.

## Working process

1. A human asks a question or states a need.
2. The agent researches and proposes a plan in chat. The human adjusts it until it is approved.
3. The agent creates a GitHub issue from the issue form with the approved plan (status Backlog).
4. A human sets the label `approved :+1:`, manually or by asking the agent to do it on their behalf. Work may now start.
5. The agent creates a branch (`agent/<issue-number>-<slug>`) and pushes it right away, still empty, so the issue moves to
   In progress. Then it does the work and reports back.
6. The agent runs the smoke test, a script a human can run as well, and fixes the problem first when it fails (see
   [Smoke tests](./docs/contributors/process.md#smoke-tests)).
7. The agent opens a pull request that closes the issue and requests a review from the human who initiated the issue (see
   [Request the review](./docs/contributors/process.md#request-the-review)). A human reviews it.
8. This repository lets the agent merge: after a human approved the pull request on GitHub, the agent squash-merges it (see
   [Merge after the approval](./docs/contributors/process.md#merge-after-the-approval)). A human can always merge it first.

Progress is tracked with the GitHub issue status. A workflow mirrors it in one `status:` label, so never set those labels by hand;
see [docs/contributors/process.md](./docs/contributors/process.md#issue-status). The label set is in
[github-labels.jsonc](./plugins/kite-workflow/skills/sync-labels/assets/github-labels.jsonc). While you wait for an answer from a
human, ask the question in an issue comment and set the label `needs input :speech_balloon:`.

After the merge, by the agent or reported by a human, the agent cleans up: fast-forward the default branch, delete the local
branch, prune remote references, confirm the remote branch is gone, check that the issue status is Done and run the smoke test again on the default
branch (see [After a merge](./docs/contributors/process.md#after-a-merge)).

The agent comments on the issue when work starts, when the pull request is in review and when the issue is done. The last two
comments contain the smoke test result (see [Progress comments](./docs/contributors/process.md#progress-comments)).

## Rules that must not be broken

- Do not push to `main`. Work on a branch and open a pull request.
- Do not approve pull requests, delete branches you did not create, or create releases or tags.
- Do not merge a pull request, except your own for an approved issue under the conditions of
  [Merge after the approval](./docs/contributors/process.md#merge-after-the-approval). Never bypass a rule.
- Do not start work on an issue without the label `approved :+1:`, and do not set that label on your own initiative. Only on an
  explicit human request in the current chat.
- The label `approved :+1:` covers the work on that issue: commit, push to its `agent/**` branch, comment on the issue, open the
  pull request, request the review and merge it after a human approved it, without asking again.
- Ask first when the work goes beyond the approved plan, and before any other action that is hard to reverse or visible to
  others, such as creating issues, deleting labels or changing repository settings.
- Never commit secrets, tokens or private keys.

## Conventions

- File format follows [.vscode/settings.json](./.vscode/settings.json): UTF-8 without BOM, LF line endings, four spaces
  in PowerShell, two spaces in JSON, JSONC and YAML.
- `camelCase` keys in JSON files, `PascalCase` for public PowerShell identifiers, approved verbs for commands.
- Commit and pull request titles are Conventional Commits: `<type>: <Capitalized summary>`. Pull requests are squash-merged.
- Agent-created issues use the sections of the agent task form, in that order
  ([.github/ISSUE_TEMPLATE/01-agent-task.yml](./.github/ISSUE_TEMPLATE/01-agent-task.yml)): goal, context, proposed plan,
  risk and impact, smoke test, decision log.
- Smoke tests are written in PowerShell, because that is the default shell of the humans reviewing them. Do not use `grep`,
  `sed` or other Unix tools in them.
- Windows with Git Bash has no Python. Use PowerShell or editor tooling for scripted edits.

## Changing plugins

- Make one plugin per audience, so nobody loads skills they do not need. Names are `kebab-case` and permanent: users have to
  migrate when a published plugin is renamed.
- Write `MSCKite™` in names people read, such as `displayName`, `author` and `owner`. Identifiers stay plain (`msckite`,
  `kite-workflow`), because Claude Code rejects other characters there.
- Raise `version` in the plugin's `plugin.json` with every change to that plugin, using semantic versioning. Users do not receive
  a change without it. Do not set a version in `marketplace.json`.
- Keep skills short and tool-neutral, and let the rules of the target repository go first. The `description` says what the skill
  does and when to use it, because the agent selects a skill by it.
- When the process in `docs/contributors/process.md` changes, check whether the skills `create-issue` and `work-on-issue`
  must change too.
- The skill `setup-issue-workflow` holds copies of the workflows, the issue form and the pull request template in `.github/`. Change both;
  a test compares them.
- The skills of `kite-agent` work with a module that changes fast. Let them read the documentation of the version in use instead of
  holding a copy, and never let them apply changes in Azure or Entra ID.
- The files of `kite-container` decide what an unattended agent can reach. Keep the host checkout and host credentials out of the
  container, and add an isolation check for every new way in.
- Add every plugin to the table in the README, with its version badge there and in its own README, and run `claude plugin validate <path> --strict` on the root and on the plugin.

## Repository map

- `.claude-plugin/marketplace.json` - the marketplace `msckite`, with one entry per plugin.
- `plugins/<name>/` - one folder per plugin: manifest, README and skills.
- `schemas/` - the schemas of the label file and of `.github/kite-workflow.json`.
- `.github/` - issue forms, pull request template and workflows.
- `docs/` - contributor and consumer documentation.
