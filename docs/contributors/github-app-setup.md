<!-- omit from toc -->
# GitHub App setup (agent identity)

The agent must not work with your identity and all your privileges. It gets its own identity: a **GitHub App** owned by the
`msckite` organization. A GitHub App has its own name and avatar, needs no paid seat on the Team plan, uses short-lived tokens and
only has the permissions you grant.

> [!NOTE]
> This guide was written before the App existed and has since been followed with the real App; the notes in
> [Let Claude Code use the App](#let-claude-code-use-the-app) and the [smoke test](#smoke-test) list what was verified and what
> is still open.

<!-- omit from toc -->
## Table of Contents

- [Create the App](#create-the-app)
- [Permissions](#permissions)
- [Keep the private key safe](#keep-the-private-key-safe)
- [Restrict who manages the App](#restrict-who-manages-the-app)
- [Install the App](#install-the-app)
- [Let Claude Code use the App](#let-claude-code-use-the-app)
- [Remove personal credentials from the agent](#remove-personal-credentials-from-the-agent)
- [Smoke test](#smoke-test)

## Create the App

1. Open **Organization settings** > **Developer settings** > **GitHub Apps** > **New GitHub App** for `msckite`.
2. Name it, for example `MSCKite™ Agent`. GitHub derives the bot's login from the name as a URL-safe slug followed by `[bot]`.
   The slug is shown on the App's **Public page**; use that login in rulesets and documentation.
3. Homepage URL: the repository URL.
4. Disable **Webhook** (Active). The agent pulls, GitHub does not push events to it.
5. Under **Where can this GitHub App be installed?** choose **Only on this account**.
6. Select **Create GitHub App**. The creation form has no logo field.
7. Once the App exists, its settings page has this menu. The next steps refer to these pages:

   | Page | Used for |
   | ---- | -------- |
   | **General** | Display information, the logo (step 8) and the **Webhook** setting (step 4, check it is off) |
   | **Permissions & events** | [Permissions](#permissions) |
   | **Credentials** | [Private key](#keep-the-private-key-safe) |
   | **Install App** | [Installation](#install-the-app) |
   | **App managers** | [Who may manage the App](#restrict-who-manages-the-app) |

   The pages **Optional features**, **Advanced** and **Public page** need no changes.

8. On **General**, **Display information** has an **Upload a logo...** button. Upload a logo that is clearly different from
   your own avatar, so you can see who wrote what. The logo appears as the bot's avatar.

## Permissions

Open **Permissions & events** and grant the least privilege that the process needs, as **Repository permissions**:

| Permission | Access | Why |
| ---------- | ------ | --- |
| Metadata | Read | Required by GitHub for every App. |
| Contents | Read and write | Push commits to `agent/**` branches. |
| Pull requests | Read and write | Open and update pull requests. |
| Issues | Read and write | Create issues and set labels. |

Leave **Organization permissions**, **Account permissions** and **Enterprise permissions** on their default, **No access**.
Only the four repository permissions above are needed.

Do **not** grant Administration, Workflows, Actions or Environments. Without Administration the App cannot change rulesets, and
without a bypass entry it cannot push to protected branches. The App's Pull requests and Contents permissions would allow a
merge in principle, so what stops it is the [ruleset](./rulesets.md): a merge needs one human approval, and the App is not on
the bypass list. Never add the App to a bypass list.

> [!IMPORTANT]
> Setting the label `approved :+1:` is a human gate, but Issues write also allows the App to do it. Only the agent rule in
> [AGENTS.md](../../AGENTS.md) forbids it. The technical control is the merge, see [rulesets.md](./rulesets.md).

## Keep the private key safe

1. In the App settings > **Credentials** > **Key pairs** tab, generate a key pair. GitHub downloads a `.pem` file once. The key
   cannot be created on the creation form, only after the App exists.
   Ignore the **Client secrets** tab: client secrets are for user sign-in (OAuth), which the agent does not use.
2. Store it **outside every repository**, in a PowerShell secret vault, see [secret-management.md](./secret-management.md).
   Do not put it in a project folder, and do not paste it into a chat or an issue.
3. Rotate the key when a person with access leaves, or when you suspect it leaked. Delete the old key under **Credentials**.

`.gitignore` already blocks `*.pem` and `*.key`, as a second line of defence.

## Restrict who manages the App

Under **App managers**, keep the list as short as possible. A manager can change the App's permissions and generate keys, so
only trusted humans belong there. The agent is never an App manager.

## Install the App

Do this last, after the permissions are set and the private key is generated, because the installation redirects you away from
the App settings.

1. Open the App settings > **Install App**, and select **Install** next to `msckite`.
2. Choose **Only select repositories** and select `az-platform-kite-agent`. Add other repositories one by one.
3. After you select **Install**, GitHub redirects you to the installation page, not back to the App settings. To return to the
   App settings, open **Organization settings** > **Developer settings** > **GitHub Apps** and select **Edit** next to the App.

Never choose **All repositories**.

## Let Claude Code use the App

A GitHub App authenticates in two steps: sign a short-lived JWT with the private key, then exchange it for an **installation
token** that expires after one hour. The `gh` CLI uses the token through `GH_TOKEN`.

Two scripts in [scripts](../../scripts) do this for you:

- [Get-AgentToken.ps1](../../scripts/Get-AgentToken.ps1) reads the private key from the vault (see
  [secret-management.md](./secret-management.md)), signs the JWT, looks up the installation of the repository and requests an
  installation token that is limited to that one repository. The key and the token stay in memory.
- [Start-Agent.ps1](../../scripts/Start-Agent.ps1) sets `GH_TOKEN` for the process only, makes git push with the token, sets the
  bot as the git author, checks that `gh api user` fails (an installation token is not a user), starts `claude`, and restores
  your environment when `claude` exits. It never falls back to your own login: without a token it stops.

Set the **Client ID** (shown on **General**; an identifier, not a secret) once in your own terminal profile:

```powershell
[Environment]::SetEnvironmentVariable('KITE_AGENT_CLIENT_ID', '<client-id>', 'User')
```

A terminal that was already open does not see the new value, but the scripts also read the saved user-level value, so the
restart is not needed. Without a Client ID they stop.

Then start the agent from the repository, instead of starting `claude` directly:

```powershell
./scripts/Start-Agent.ps1            # starts claude as the bot
./scripts/Start-Agent.ps1 -WhatIf    # shows the steps, creates no token
```

The script needs the Claude Code CLI. It uses, in this order: `-ClaudePath`, `KITE_AGENT_CLAUDE_PATH`, the default install
location `~/.local/bin/claude.exe`, then `claude` on your PATH. The script stops, and does not fall back to anything else, when it
cannot find an executable.

> [!NOTE]
> The script gives the process it starts the token. A session in the Claude desktop app runs in the app's own process, so start
> the app through the script: quit the app completely (including the tray icon), then run
> `./scripts/Start-Agent.ps1 -ClaudePath '<path of the desktop app exe>'`. Verified on 2026-11-01 ([issue #15](https://github.com/msckite/az-platform-kite-agent/issues/15)):
> a desktop app session started this way runs as the bot, with the same checks as the CLI session. Parts of the app that use its own
> GitHub login are not covered. Restart the app through the script after the token expires.

The token expires after one hour. Restart the script when it runs out; the script prints the expiry time. A script run without
the App (for example while the vault is not set up) fails instead of using your login.

> [!NOTE]
> Verified with the real key on 2026-10-31: the token exchange, a token limited to this repository, the bot as git author and
> committer, the push to an `agent/**` branch through the credential helper, and the ruleset rejecting a push to `main`.
> Verified on 2026-11-01 ([issue #11](https://github.com/msckite/az-platform-kite-agent/issues/11)): the bot opened a pull request
> and `gh pr merge --squash` was rejected with "the base branch policy prohibits the merge", so the ruleset stops the App from
> merging. The JWT and `-WhatIf` run are also covered offline by `Invoke-Pester ./scripts/tests`. Verified on 2026-11-01 (issue #15): the Claude desktop app
> acting as the bot, and GitHub rejecting the bot's approval of its own pull request (`Can not approve your own pull request`).
> Verified on 2026-12-27 ([az-platform-kite issue #132](https://github.com/msckite/az-platform-kite/issues/132)):
> GitHub accepts a push to an `agent/**` branch without a workflow change, and rejects one that changes a file
> in `.github/workflows`, because the App has no Workflows permission.

> [!IMPORTANT]
> An approval by the App counts toward the required review of the ruleset: the App needs Pull requests write to open pull
> requests, and that permission also allows reviews. Verified on 2026-11-01 ([issue #18](https://github.com/msckite/az-platform-kite-agent/issues/18)):
> a code owner review does not help, but the commit status `human-approval` does. With the bot as the only approver the status stays
> `failure` and the pull request stays `BLOCKED`; after an approval of a human with write access it is `success` and the pull
> request is `CLEAN`. See [rulesets.md](./rulesets.md).

In workflows, use the `actions/create-github-app-token` action with the App id and key stored as a repository variable and secret.

## Remove personal credentials from the agent

The agent must not reuse your identity through another route:

- Remove or disable integrations that act as you, for example a GitHub connector in an AI tool that uses your account.
- Start Claude Code from a terminal where `GH_TOKEN` is the installation token. Do not sign `gh` in with your own account in
  that terminal.
- Use Auto mode only in a session that runs as the App, where the ruleset stops a merge. Keep Claude Code on permission prompts
  in a session with your own login, because an admin can bypass the ruleset.

## Smoke test

Run these in a session that [Start-Agent.ps1](../../scripts/Start-Agent.ps1) started, so `GH_TOKEN` is the installation token
and the git identity is the bot's. The commands work in PowerShell and in Bash. In Claude Code, type `!` once at the start of
the prompt and paste the lines after it; `!` runs the whole input in Bash, so a `!` on later lines is part of the command.

### Who am I

An installation token has no authenticated user, so `gh api user` answers `403 Resource not accessible by integration`. That
error is the expected result, not a fault. Prove the identity with endpoints an installation token can use:

```shell
gh api user                                   # expect: 403 Resource not accessible by integration
gh api installation/repositories --jq '.repositories[].full_name'    # expect: only msckite/az-platform-kite-agent
gh api 'users/msckite-agent%5Bbot%5D' --jq '{login, type}'           # expect: msckite-agent[bot], Bot
git var GIT_AUTHOR_IDENT                      # expect: msckite-agent[bot] <...+msckite-agent[bot]@users.noreply.github.com>
```

`installation/repositories` only works with an installation token. A personal token fails there, and one that lists more than
this repository was not limited by [Get-AgentToken.ps1](../../scripts/Get-AgentToken.ps1).

### Push and authorship

Push a commit that the bot authors, without changing your local branch, and check how GitHub attributes it:

```shell
git push origin "$(git commit-tree 'HEAD^{tree}' -p HEAD -m 'test: App identity'):refs/heads/agent/app-test"    # expect: accepted
gh api repos/msckite/az-platform-kite-agent/commits/agent/app-test --jq '.author.login, .committer.login'
                                              # expect: msckite-agent[bot] twice
git push origin HEAD:main                     # expect: rejected, GH013 repository rule violations
gh pr merge <throwaway-pr-number> --squash    # expect: rejected, base branch policy prohibits the merge; use a throwaway pull request
git push origin --delete agent/app-test       # clean up
```

`gh pr view --json author` shows a bot as `app/msckite-agent`. That is how GraphQL names an app; REST
(`gh api repos/msckite/az-platform-kite-agent/pulls/<n> --jq .user.login`) shows `msckite-agent[bot]`.

If `.author.login` is empty, GitHub could not link the e-mail address to the bot: check that `Start-Agent.ps1` found the bot id
(the address must start with `<id>+`).
