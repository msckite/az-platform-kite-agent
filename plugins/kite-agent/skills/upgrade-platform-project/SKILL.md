---
name: upgrade-platform-project
description: Upgrades a repository that uses the MSCKite.Azure.Platform PowerShell module (Azure Platform Kite) to a newer version - the pin, the config, the copied GitHub workflows and a preview that compares old and new, ending in a pull request. The user applies it. Use when the user asks to upgrade, update or bump Kite, the module version or kiteVersion, or to check what a new Kite release means for their project. Not for starting a project, downgrading, Azure DevOps, updating the plugin itself, or changing Bicep or application code.
argument-hint: "[target version]"
---

# Upgrade a platform project

A new Kite version is more than a new number in `kiteVersion`: config keys get renamed, and the workflows in the repository are copies
that don't change by themselves. You prepare the upgrade and show what it does in Azure and Entra ID.

**The user applies the platform, never you.** So never run these yourself, also not when the user asks for it. Give the command and
let the user run it:

- `Set-Platform`, `Set-PlatformProject` or a `Set-Platform...` phase command without `-WhatIf`
- `Grant-PlatformGraphPermission` without `-WhatIf`
- A workflow run that applies or deploys, such as `gh workflow run platform-cd.yml`
- Anything that creates or stores a token or password. Never ask the user to paste one in the chat.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md`, and follow them for issues, branches,
commits and pull requests. Run the commands in PowerShell 7.4 or later, from the root of the repository.

Without a `config/global-config.jsonc` there is nothing to upgrade: use the skill `start-platform-project`.

## 1. Check

Change nothing in the repository in this step.

| Check | How |
| ----- | --- |
| Current version | `kiteVersion` in `config/global-config.jsonc` on the updated default branch. |
| Newest version | `Find-PSResource MSCKite.Azure.Platform -Repository PSGallery` and `gh release list -R msckite/az-platform-kite`. |
| Sign-ins | `Get-PlatformContext -All`. Ask whether the tenant, subscription and GitHub account are the right ones. |
| Working tree | `git status`. Ask what to do with changes that are not committed. |
| Who applies | With `.github/workflows/platform-cd.yml`, a merge applies the platform. Without it, the user applies it from their computer. |

- **The target is the newest stable release**, unless the user names another one. Use a prerelease only when they ask for it.
- **An empty `kiteVersion`** means that the pipelines already install the latest release. Ask which version was applied last, and say
  that pinning is part of the upgrade.
- **Nothing newer**: say so and stop.

Both versions of the module are needed. Propose `Install-PSResource MSCKite.Azure.Platform -Version <version> -Repository PSGallery` for each one that is
missing, and install only after a yes. Then download the files of both releases with the target module. In the commands, `<old>` is
the current version and `<new>` the target:

```powershell
Import-Module MSCKite.Azure.Platform -RequiredVersion <new>
Get-PlatformTemplate -IncludedFolders templates, schemas, docs/consumers -Branch v<new> -OutputFolder ./.tmp/<new>
Get-PlatformTemplate -IncludedFolders templates -Branch v<old> -OutputFolder ./.tmp/<old>
```

Never commit `.tmp`. If it is not in `.gitignore`, add it in step 4. A prerelease such as `8.0.0-prev1` is imported with
`-RequiredVersion 8.0.0`, and its tag is `v8.0.0-prev1`.

## 2. Explain what changes

Kite changes fast, so trust the downloaded files and release notes over what you remember and over this skill.

1. Read `.tmp/<new>/docs/consumers/upgrade-path/README.md`, and every guide between the current version and the target, the oldest
   first. A release without a guide needs no change of its own.
2. Read the release notes of each release in between:
   `gh release view v<version> -R msckite/az-platform-kite --json body --jq .body`.

Tell the user in a short list what this means for **their** files, what they have to do by hand and whether anything gets a new name or
is created again. Then let them decide whether to go on.

## 3. Take a baseline

Preview with the **old** version before you change anything, so you don't blame the upgrade for differences that were already there.
Each version needs its own process, because one session can't load two:

```powershell
pwsh -NoProfile -Command {
    param($version)
    Import-Module MSCKite.Azure.Platform -RequiredVersion $version -ErrorAction Stop
    $preview = Set-Platform -WhatIf
    $preview | Format-List StoppedAtPhase, PhasesWithErrors | Out-String -Width 250
    @($preview.SecurityGroups) + @($preview.EnvironmentIdentities) | ForEach-Object {
        $who = $_.DisplayName ?? $_.IdentityName
        $_.RoleAssignments | Select-Object @{ n = 'Who'; e = { $who } }, Role, Action, Scope
    } | Sort-Object Who, Role, Scope | Format-Table -Wrap | Out-String -Width 250
} -args <old> | Set-Content ./.tmp/preview-<old>.txt
```

Read the file. If the old version reports errors or can't run, tell the user. Go on only when they agree to an upgrade without a
baseline.

## 4. Change the config

Work on a branch, not on the default branch.

1. Set `kiteVersion` to the target.
2. Make the changes of the guides to the files in `config/`, the oldest guide first. Keep comments, values and every `${...}`. Change
   only what a guide asks for, and ask when you can't tell how a guide applies to their config.
3. Set each `templateVersion` to the one in the same file under `.tmp/<new>/templates/config`.
4. Point every `$schema` link to a schema of Kite at the target, `refs/tags/v<new>`, also one that points to `main`. That way an editor
   checks the config against the version you use.
5. Change scripts of the repository that the guides affect, such as ones that call a renamed command or read a renamed property.
6. Check the config against the new schemas:

   ```powershell
   foreach ($file in Get-ChildItem ./config -Recurse -Filter *.jsonc) {
       $schema = "./.tmp/<new>/schemas/$($file.BaseName).schema.json"
       if (Test-Path $schema) {
           $valid = Test-Json -Path $file -SchemaFile $schema -Options IgnoreComments, AllowTrailingCommas
           "$($file.Name): $valid"
       }
   }
   ```

## 5. Update the workflows

`.tmp/<new>/templates/github/workflows/manifest.jsonc` lists which template (`source`) becomes which file (`destination`). Handle the
destinations under `.github/` that exist in the repository. Never use `New-PlatformWorkflow -Force`: it overwrites the changes of the
user, also their infrastructure code.

Compare three files: the old template, the new template and the file of the user. Ignore differences in line endings.

| Situation | Do |
| --------- | -- |
| Old and new template are the same | Keep the file of the user |
| The user's file equals the old template | Take the new template |
| Both changed | Merge them: `git merge-file -p <user's file> <old template> <new template>`, on copies with the same line endings |
| A conflict, or a change you don't understand | Show both sides and let the user decide |

- A new file that an updated workflow needs, such as a shared workflow or a script, is added. Don't add bundles that the repository
  doesn't have yet. You may mention them.
- A renamed or removed template follows the guide.
- Leave `.github/release-please/manifest.json` alone: it holds the released versions of the user.
- `config/`, `iac/` and `src/` also appear in the manifest. They belong to the user, and you don't copy them.

## 6. Preview and compare

Run the command of step 3 again with `<new>`, and compare:

```powershell
Compare-Object (Get-Content ./.tmp/preview-<old>.txt) (Get-Content ./.tmp/preview-<new>.txt)
```

If it reports an error, explain the cause, fix it and run it again. Then explain the result in plain words, in this order:

1. **Roles**: every role that is added, removed or moved to another scope or holder. Name each Owner, Contributor and User Access
   Administrator.
2. **New or replaced resources**: resource groups, security groups, identities and GitHub environments that the old preview didn't
   create. A renamed resource is a new one, and Kite may leave the old one behind.
3. What else changes, and what was already different in the baseline.

The `What if` lines leave out the roles of everything that doesn't exist yet, so take the roles from the tables. Versions word their
output differently: a different line is not always a different resource. The preview does not prove that applying succeeds. When it
shows something that no guide or release note explains, stop and ask the user.

## 7. Hand over

1. Read the `on:` section of each workflow in `.github/workflows/`. Tell the user **what a merge runs**: with `platform-cd` it applies
   the platform with the new version, and changed infra or workload workflows may deploy.
2. When a guide asks for a step before the merge, such as granting a permission or applying from their own computer first, list it and
   wait until the user did it.
3. Ask whether to commit, push and open the pull request. Put in the pull request: the versions, the guides you followed, the changed
   files and the comparison of the previews, without IDs or account names.
4. If `platform-ci` runs on the pull request, check its result and report it.
5. Without `platform-cd`, give the user the command to run after the merge, from the root of the updated default branch:

   ```powershell
   Import-Module MSCKite.Azure.Platform -RequiredVersion <new>
   Set-Platform
   ```

6. Stop here and ask them to tell you when it is merged and applied, or to share the error.

## 8. Check the result

Run the preview of step 3 with `<new>` on the updated default branch. Every role should be `Unchanged`, and only `Set secret` and
`Update GitHub environment` lines should remain. Report anything else, and check the runs that the merge started with `gh run list`.

End with what is upgraded, what you did not check and what is left for the user, such as old resources they may want to remove.
