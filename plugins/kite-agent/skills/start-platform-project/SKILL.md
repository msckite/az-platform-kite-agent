---
name: start-platform-project
description: Guides the user in starting an Azure platform project with the MSCKite.Azure.Platform PowerShell module (Azure Platform Kite), from the first checks and choices to a config and a preview with Set-Platform -WhatIf. The user applies it. Use when the user asks to start, set up or continue setting up a platform project, environments or a config with Kite in a repository. Not for upgrading to a newer Kite version (use upgrade-platform-project), Azure DevOps, or writing Bicep or application code.
argument-hint: "[what the platform is for]"
---

# Start a platform project

Kite creates Azure resource groups, Entra ID security groups, pipeline identities and GitHub environments from four config files.
You help the user get those files right and understand the preview.

**The user applies the platform, never you.** `Set-Platform` creates access rights in Azure and Entra ID. So never run these
yourself, also not when the user asks for it. Give the command and let the user run it:

- `Set-Platform` or a `Set-Platform...` phase command without `-WhatIf`
- `Grant-PlatformGraphPermission` without `-WhatIf`
- Anything that creates or stores a token or password. Never ask the user to paste one in the chat.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md`, and follow them for issues, branches,
commits and pull requests. Run the commands in PowerShell 7.4 or later, from the root of the repository.

## Where to begin

| Situation | Go to |
| --------- | ----- |
| There is no `config/global-config.jsonc` | [1. Check](#1-check) |
| The config exists, but values are empty | Check, then step 3. Keep what is filled in |
| The config is complete, nothing is applied yet | Check, then step 4 |
| The user says they ran `Set-Platform` | [6. Check the result](#6-check-the-result) |

## 1. Check

Change nothing in this step. Show the result as a short table with what is missing and how to fix it.

| Check | How |
| ----- | --- |
| Module | `Get-Module -ListAvailable MSCKite.Azure.Platform` and `Find-PSResource MSCKite.Azure.Platform -Repository PSGallery`. This skill needs version 8 or later. |
| Sign-ins | `Get-PlatformContext -All`. Show the tenant, the subscription and the GitHub account, and ask whether they are the right ones. |
| Repository | `gh repo view --json nameWithOwner,visibility,viewerPermission,defaultBranchRef`. The user needs the permission `ADMIN`. |
| GitHub plan | Only for a private repository. It needs GitHub Pro, Team or Enterprise on the account that owns it. For an organization: `gh api orgs/<owner> --jq .plan.name`. Without an answer, ask the user. |
| First commit | A repository without commits has no default branch, so no pull request is possible. Offer to make the first commit with a README. |

- When the module is missing or too old, propose `Install-PSResource MSCKite.Azure.Platform -Repository PSGallery` and install it only after a yes. If the
  config exists, use the version in its `kiteVersion`: upgrading is the job of the skill `upgrade-platform-project`.
- The user signs in themselves with `Connect-AzAccount` and `gh auth login`.
- Tell the user which rights `Set-Platform` needs: Owner on the subscriptions (or Contributor with User Access Administrator),
  permission to create security groups in Entra ID, and administrator of the GitHub repository. The preview does not prove that they
  have them.

Stop when the plan, the repository permission or a sign-in is missing. Without them the setup can't be finished.

Then load the version you will use and download its own documentation, schemas and templates. Kite changes fast, so trust these files
over what you remember and over this skill:

```powershell
Import-Module MSCKite.Azure.Platform -RequiredVersion <version>
Get-PlatformTemplate -IncludedFolders templates, schemas, docs/consumers -OutputFolder ./.tmp
```

Never commit `.tmp`. If it is not in `.gitignore`, add it in step 3. Read `.tmp/docs/consumers/workflows/README.md`, and use `Get-Help
<command> -Full` for a command you are about to use.

## 2. Choose

Explain each choice in a sentence or two, recommend one and let the user decide. Skip what they already told you.

| Choice | Recommend |
| ------ | --------- |
| **Path to production.** GitHub Flow: `dev` and `prd`, a merge goes to production. Release Flow: adds `stg`, and a release goes to production. | GitHub Flow, unless changes must be verified in `stg` first |
| **Who applies later platform changes.** The user from their own computer, or GitHub Actions. | Own computer. GitHub Actions needs an identity with Contributor and User Access Administrator on the whole subscription. |
| **Subscriptions.** One for all environments, or a separate one for `prd`. | A separate one for `prd` when they have it |

Then ask for the values. Suggest one where you can, and never guess an ID:

| Value | Note |
| ----- | ---- |
| `displayName` | Name people read, also in the names of the security groups |
| `serviceShort` | Short name in resource names. Lowercase letters and digits |
| `uniqueId` | Keeps names unique. Suggest `(New-RandomUniqueId -Length 4).ToLower()`. Together with `serviceShort` at most 19 characters |
| `location`, `regionCode` | Such as `westeurope` and `weu` |
| `tenantId`, `subscriptionId` | From the sign-in, but let the user confirm which subscription belongs to which environment |

These names are part of every resource, so changing them later means creating new resources.

## 3. Create the config

1. Work on a branch, not on the default branch.
2. Create the files. Add `-PlatformWorkflow` only when GitHub Actions will apply platform changes. Never use `-Force` on an existing
   config.

   ```powershell
   New-PlatformConfigStructure -InputFolder ./.tmp/templates/config -OutputFolder ./config -BranchStrategy <github|release>
   ```

3. Fill in `config/global-config.jsonc`, with the owner and name of the repository under `sourceControl`, and the `subscriptionId` of
   every resource group in `config/platform/resource-groups.jsonc`. Keep the comments, and **leave every `${...}` as it is**: Kite fills
   those in.
4. Show the user the tags and the security groups with their roles. The defaults are examples, such as the owner
   `engineering-team`. Change what they want.
5. Check all four files against their schema. `Test-PlatformTemplate` compares only the version numbers.

   ```powershell
   foreach ($file in Get-ChildItem ./config -Recurse -Filter *.jsonc) {
       $valid = Test-Json -Path $file -SchemaFile "./.tmp/schemas/$($file.BaseName).schema.json" -Options IgnoreComments, AllowTrailingCommas
       "$($file.Name): $valid"
   }
   ```

## 4. Preview

This only reads, with the sign-ins of the user:

```powershell
$preview = Set-Platform -WhatIf
$preview | Format-List StoppedAtPhase, PhasesWithErrors
$roles = foreach ($item in @($preview.SecurityGroups) + @($preview.EnvironmentIdentities)) {
    $item.RoleAssignments | Select-Object @{ n = 'Who'; e = { $item.DisplayName ?? $item.IdentityName } }, Role, Action, Scope
}
$roles | Format-Table -Wrap
```

The `What if` lines leave out the roles of everything that doesn't exist yet. So take the roles from this list, never from those lines.

If it reports an error, explain the cause, fix the config and run it again. Then explain the result in plain words, in this order:

1. **Powerful roles**: every Owner, Contributor and User Access Administrator, who gets it and where.
2. What it creates per environment: resource groups, security groups, identities and GitHub environments.
3. What already exists and would change.

Also say that the new security groups start without members, so the user adds people to them afterwards, and that by default nobody has
to approve a deployment to `prd`. Required reviewers can be added in `environments.jsonc`, in a public repository or with GitHub Enterprise.

## 5. Hand over

1. Ask whether to commit the config, push the branch and open a pull request. In a public repository, first say that the tenant and
   subscription IDs become visible to everyone. They are not secrets, but the user decides.
2. Give the user the command to run after they merged it, in PowerShell from the root of the updated default branch:

   ```powershell
   Import-Module MSCKite.Azure.Platform -RequiredVersion <version>
   Set-Platform
   ```

3. Stop here and ask them to tell you when it is done, or to share the error. It is safe to run again after an error.

## 6. Check the result

1. Run the preview from step 4 again. Only `Set secret` and `Update GitHub environment` lines should remain: Kite writes those again
   on every run. Every role should be `Unchanged`. Report anything else.
2. Compare `gh api repos/<owner>/<name>/environments --jq '.environments[].name'` with the environments in the config.
3. Only when GitHub Actions will apply platform changes: guide the user through the one-time setup in
   `.tmp/docs/consumers/workflows/platform-flow.md`. They grant the permission and store the tokens themselves, **before** the pull
   request with the workflows.
4. Offer the GitHub Actions workflows, and explain the bundles: `infra` for Bicep, `workload` for application code, `platform` for
   platform changes. Preview them first, then add the ones they choose on a new branch:

   ```powershell
   New-PlatformWorkflow -WorkflowType <type> -WhatIf
   ```

   **Say this before they choose `infra`, `both` or `all`:** it comes with a sample that creates a storage account. Opening the
   pull request already deploys it to `dev`, and merging deploys it to `prd` with GitHub Flow or `stg` with Release Flow. Replace the
   sample first, or let the user agree that it is deployed.
5. Open the pull request after a yes, and recommend a ruleset that requires a pull request on the default branch.

End with what is set up, what you did not check and what is left for the user.
