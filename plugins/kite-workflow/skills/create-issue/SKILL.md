---
name: create-issue
description: Turns a need into a GitHub issue with a plan the user agreed on. Researches first, proposes the plan in chat and creates the issue only after a clear yes. Use when the user asks to create, open, write or draft a GitHub issue, or to put a plan from the chat in an issue. Not for only discussing an idea, and not for starting the work on an issue.
argument-hint: "[what you need]"
---

# Create an issue

The issue holds the plan that a human approves and an agent carries out later, maybe in another session. So it must be clear to
someone who has not seen this chat.

The rules of the repository come first. Read its `AGENTS.md`, `CLAUDE.md` and `CONTRIBUTING.md` before you start, and follow
them where they differ from this skill.

This skill uses the GitHub CLI (`gh`). If `gh auth status` fails, ask the user to sign in and stop. Run the commands from the folder
of the repository, or add `--repo <owner>/<name>` when the user names another one.

## 1. Research

1. Look at the code, the documentation and the related issues that matter for this need. Change nothing.
2. Check whether an issue about it already exists. If so, show it and ask whether to use that one instead:

   ```bash
   gh issue list --state all --search "<keywords>"
   ```

3. Ask the user only what you can't find out yourself and what changes the plan.

If the need consists of independent parts, propose an issue for each of them.

## 2. Propose the plan

Show the user in chat:

- The goal and the steps, in short, and what is not included.
- What can go wrong and what is hard to undo.
- How a human can check the result.
- The title and the labels you would use.

Adjust it until the user agrees. **The request for an issue is not yet an agreement with the plan.** Create the issue only after a
clear yes to the plan you showed. When the plan was already agreed in this chat, don't ask for it again.

## 3. Write the issue

`gh` skips the issue forms, so follow the sections yourself. Look in `.github/ISSUE_TEMPLATE/` and choose the form or template that
fits. For a form, use each `label` as a `###` heading, in the same order. Without one, use these sections:

| Section | Content |
| ------- | ------- |
| Goal | What is true when this is done, and why. |
| Context | Background, constraints and decisions so far. |
| Proposed plan | The numbered steps the user agreed on, and what is out of scope. |
| Risk and impact | What can go wrong, what changes and what is hard to undo. |
| Smoke test | A command or short steps that a human can run, with the expected result. |
| Decision log | Every decision with the date and who made it, human or agent. |

- **Human steps**: when a human has to do something, the proposed plan names that exact step, such as "a human pushes the
  commit that changes the workflow", so it is not read as covering the whole work.
- **Title**: in the style of the repository, or else `<type>: <Capitalized summary>`, such as `fix: Handle an empty label file`.
- **Labels**: one for the type of work. Use only labels that exist (`gh label list --limit 200`), and never set a `status:` label.
- **Private information**: everyone who can see the repository can read the issue, and old versions of the text stay visible. Leave
  out secrets, personal data and names of customers or internal sources. When something might be private, ask first.

## 4. Create it

Write the text to a temporary file outside the repository, so quotes and code blocks stay intact:

```bash
gh issue create --title "<title>" --body-file <file> --label "<label>"
```

If the text contains the issue number, such as in a branch name, fill it in afterwards with `gh issue edit <number> --body-file <file>`.

## 5. Hand over

Give the user the link. The issue still needs an approval before the work starts:

- If the repository has a label that means approved, such as `approved` with or without an emoji, say that the user can set it. Set it
  yourself only when the user explicitly asks for that in this chat.
- Don't start the work. When the user approves the issue and asks to start, continue with the skill `work-on-issue`.
