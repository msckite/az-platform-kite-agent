---
name: remove-agent-container
description: Removes the agent container that a repository has in .devcontainer/agent, by deleting its files through a pull request after the user approves, and gives the user the commands for Docker and the token and access to revoke. Use when the user asks to remove, delete, drop or decommission an agent container. Not for stopping or rebuilding one, for removing a feature or tool from it (the skill change-agent-container), or for a dev container for people. Never start it as part of other work.
---

# Remove an agent container

Removing the container can destroy work that was never pushed. So the user sees what goes, and runs every command for
Docker and GitHub settings themselves.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start.

Never ask for, read or handle a token. Run nothing in Docker, do not revoke a token or change who has access, also not
when the user asks you to. Never merge the pull request.

## 1. Inspect

- Stop when `.devcontainer/agent` does not exist: there are no files to remove. When the user still has the container or
  volumes, continue at step 4 and ask for the label and volume names, or give `docker ps -a --filter label=kite-agent` and
  `docker volume ls --filter name=kite-agent-` to find them.
- Start from the updated default branch. Ask what to do with changes that are not committed.
- **Before you delete anything**, note these values, because step 4 needs them after the files are gone:
  - the label, from `$label` in `Start-AgentContainer.ps1`
  - every volume name, from `workspaceMount` and `mounts` in `devcontainer.json`
  - the folder of the clone, from `workspaceFolder`
- List the files in the folder with `git ls-files .devcontainer/agent`. Files that git does not track stay: name them.
- Search the repository for other references to `.devcontainer/agent`, such as in documentation or workflows.

## 2. Show and ask

Show the user:

- every file that is deleted, including files the repository added itself
- the line `.devcontainer/agent/*.sh text eol=lf` that leaves `.gitattributes`
- the other references, and what you propose to do with each
- **that deleting the volumes permanently loses work that the agent did not push**

Ask whether to open a pull request. **The request to remove is not the approval.** Wait for a clear yes.

## 3. Open the pull request

1. Create a branch from the updated default branch, following the rules of the repository.
2. Run `git rm -r .devcontainer/agent`.
3. Delete only the line for `.devcontainer/agent/*.sh` from `.gitattributes`. Delete the file only when nothing else is
   left in it.
4. Change other references only as the user approved.
5. Check that `git diff --cached` and `git diff` show the approved change and nothing else.
6. Commit, push and open the pull request.

Other files in `.devcontainer` stay. The user reviews and merges it.

## 4. Give the Docker commands

The user runs these in their own terminal, on every machine that ran the container. Fill in the values of step 1.

**First, look for work that is not pushed.** Give these and wait for the answer:

```powershell
$id = docker ps -aq --filter label=kite-agent=<slug>
docker start $id
docker exec -u vscode -w <folder of the clone> $id git status --short
docker exec -u vscode -w <folder of the clone> $id git log --branches --not --remotes --oneline
docker exec -u vscode -w <folder of the clone> $id git stash list
```

Empty output from the last three means that git holds no unpushed work. Ignored files, and the Claude Code sessions and
memory of the agent, are lost too. When there is work to keep, the user saves it first. When there is no container but the
volumes exist, say that you can't check them this way.

**Then warn again that this can't be undone**, and give:

```powershell
$image = docker inspect --format '{{.Image}}' $id
docker rm --force $id
docker volume rm <volume names>
docker image rm $image
```

The last command frees disk space. When Docker says that the image is in use, leave it.

## 5. List what to revoke

The login of the machine account is in the check `gh is signed in as <login>` of `test-isolation.sh`. Read it
before the files are deleted.

- **The token**: signed in as the machine account, delete the fine-grained token for this repository under
  <https://github.com/settings/personal-access-tokens>. Deleting the volume does not revoke it.
- **The access**: under the settings of the repository, remove the role of the machine account. Access can also come from a
  team or the organization. Ask first whether the account still works on the repository in another way, and do not tell the
  user to remove it from the organization, which would affect other repositories.

Keep the ruleset of the default branch: it protects the repository with or without an agent.

## 6. Hand over

Tell the user what is in the pull request, which commands and settings are left for them and that open branches and pull
requests of the agent stay. Until the merge, the start script still creates a new container.
