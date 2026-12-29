# Agent container

A container in which a coding agent works on `__REPOSITORY__`. It signs in to GitHub as the machine
account `__AGENT_LOGIN__`, clones the repository into its own volume and mounts nothing from your checkout.

> [!IMPORTANT]
> Start it from a terminal. Do not use **Reopen in Container** or attach VS Code to it: VS Code forwards your
> git credentials and SSH agent into the container, which gives the agent your own access.

## Prepare once

1. Install [Docker Desktop](https://docs.docker.com/desktop/) (on Windows with the WSL 2 backend),
   PowerShell 7.2 or later and the dev container CLI: `npm install -g @devcontainers/cli`.
2. Set up the account and its token, as described below.
3. Protect the default branch with a ruleset that requires a pull request and an approval. Classic branch
   protection is not enough, because the agent account can't read it.

## The machine account

`__AGENT_LOGIN__` is a GitHub user account for the agent only. You control it, its tokens and its access. A
human creates it and is responsible for it, and GitHub allows one free machine account next to a personal
account ([terms, section B.3](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service)).

1. Create the account by hand, with its own email address and two-factor authentication.
2. Add it to the organization `__OWNER__` as a **member**: an outside collaborator can't use a fine-grained
   token. On a paid plan, check in the billing settings whether the account uses a paid seat.
3. Give it the **Write** role on `__REPOSITORY__`, never Admin. A repository of a personal account does not
   work, also not one of the machine account itself, because an owner is an administrator.
4. When the repository has the workflow `.github/workflows/human-approval.yaml`, list `__AGENT_LOGIN__` in
   `agentLogins` of `.github/kite-workflow.json` on the default branch. Otherwise an approval by the agent counts as one by a
   human. When the workflow still has its own `agents` list, add the login there and update the workflow.
5. Signed in as `__AGENT_LOGIN__`, create one fine-grained token per repository.
   [This link](https://github.com/settings/personal-access-tokens/new?name=__TOKEN_NAME__&target_name=__OWNER__&expires_in=90&contents=write&pull_requests=write&issues=write&actions=read&statuses=read&metadata=read)
   fills in the name, resource owner, expiry and permissions. Under **Repository access**, choose **Only
   select repositories** and select `__REPOSITORY__`, which a link can't do.
6. Check the permissions against this table before you create the token:

   | Repository permission | Access |
   | --- | --- |
   | Contents, Pull requests, Issues | Read and write |
   | Actions, Commit statuses, Metadata | Read-only |

   Do not grant Workflows: a human pushes changes to `.github/workflows`.
7. By default, an owner of the organization has to approve the token
   ([token policy](https://docs.github.com/en/organizations/managing-programmatic-access-to-your-organization/setting-a-personal-access-token-policy-for-your-organization)).
   Until then, it can't reach the repository.

## Use

From the root of your checkout:

```powershell
./.devcontainer/agent/Start-AgentContainer.ps1          # start, check and open Claude Code
./.devcontainer/agent/Start-AgentContainer.ps1 -Stop    # stop the container
./.devcontainer/agent/Start-AgentContainer.ps1 -Rebuild # apply a change in this folder
```

The first time, paste the token when `gh` asks and sign in to Claude Code. Claude Code starts only when every
check shows `PASS`. When your token has expired, the script asks for a new one. To replace it earlier, sign out
first and run the script again:

```powershell
docker exec -it $(docker ps -q --filter label=kite-agent=__SLUG__) gh auth logout --hostname github.com
```

If the first run writes `devcontainer-lock.json` in this folder, commit it to pin the features.

To start from a clean clone and new sign-ins, stop the container, remove it and delete its volumes. Work that
the agent did not push is lost:

```powershell
docker rm $(docker ps -aq --filter label=kite-agent=__SLUG__)
docker volume rm kite-agent-__SLUG__-workspace kite-agent-__SLUG__-claude kite-agent-__SLUG__-gh
```

## Limits

- Network access is not restricted.
- The agent can read its GitHub token and its Claude Code sign-in, so it could send them elsewhere.
- The token is stored unencrypted in a volume, so anyone who can run Docker on your machine can read it.
- The checks can't prove that the token is limited to this repository.
- The agent can change the files in this folder on a branch. Review such changes before you merge them, and
  before you rebuild the container from them.
