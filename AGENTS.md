# Mizan — Agent Instructions

## Project and scope

Mizan is a university database project for Sharia stock screening and portfolio management. Build an understandable frontend in ASP.NET Core Razor Pages that the student can run, demonstrate, and explain.

Use `design/UI_UX.pdf` as the approved visual reference. Check the repository for newer instructions, the screen map, CSS tokens, and the database schema. Keep requirements and permissions consistent with the approved Mizan design. Record conflicts between the design, the screen map, and the task instructions before changing behavior.

This run covers the approved frontend, its navigation, and its demo interactions. Keep any production authentication, SQL Server integration, real financial data, and unapproved dashboards outside this run unless the user explicitly assigns them. See [docs/frontend-tasks.md](docs/frontend-tasks.md) for screen ownership, dependencies, and acceptance checks.

## Before editing

- Read this file, the frontend task plan, any applicable nested `AGENTS.md`, and the design pages relevant to your task.
- Run `git status --short --branch` and inspect the repository, target framework, existing code, and installed SDK. Reuse an existing Razor Pages app. If no app exists, scaffold one in the current repository with a suitable installed .NET SDK and record the target framework.
- Keep user changes intact. Treat the user's pre-existing files and staged changes as separate from agent work.
- For a material change to requirements, data definitions, roles, dependencies, or architecture, ask the user or log the conflict and continue independent work. Handle routine choices directly.

## Clean Code

- Use descriptive names, small functions with one clear responsibility, and straightforward control flow. Keep comments for business rules and decisions a reader cannot infer from the code.
- Start with the simplest complete implementation. Reuse shared layouts and components. Extract shared logic when it removes meaningful duplication. Avoid speculative classes, interfaces, factories, or dependencies.
- Keep errors and validation explicit. Review each diff and simplify anything the student would struggle to explain in a project discussion.

## Practical Clean Architecture for Razor Pages

| Responsibility | Code boundary |
| --- | --- |
| Presentation | `.cshtml` pages, layouts and partials render HTML from view models. Shared CSS and JavaScript live in `wwwroot`. |
| Request handling | C# PageModels own binding, request validation, authorization, and coordination. Keep handlers short. |
| Business rules | Use focused C# code for rules shared across requests, such as report scope and permitted actions. Keep that logic independent of Razor views and HTTP request objects where practical. |
| Data | Keep demo fixtures outside markup in a clearly labeled location. If SQL Server work is later assigned, use parameterized queries in a data-access boundary. Keep PageModels and business rules independent of SQL details. |

Add a separate service or module when there is a concrete responsibility to isolate. A rule used in one place can stay in a small focused method. Keep UI behavior separate from server-side rules and authorization.

## UI and layout

- Reuse the approved dark colors, typography, spacing, and component patterns. Use a shared layout for the authenticated chrome and a shared layout for the account screens. Keep table cells, form fields, buttons, status pills and filters consistent across roles.
- Match the desktop design and make the same routes usable at narrow widths. Keep dates intact, align numeric columns, give status and action columns breathing room, wrap long descriptions and Justification inside their bounds, and scroll wide tables within their container.
- Provide semantic labels, keyboard access, visible focus, and clear validation feedback. Use readable text and shapes for compliance states. Use empty, error or validation treatments where the flow calls for them.

## Data and permissions

- Use clearly labeled sample data until the real data task is assigned. Keep fixtures centralized, consistent across linked pages, fictional, and free of private information. Label simulated actions and stop them short of claiming a real save, report, sign-in, or database update.
- Investors use their own portfolio, transaction, alert, and report views. Public registration is for investors. A report has exactly one scope, as shown in the design.
- The Sharia scholar, labeled Sharia analyst in existing screens, manages standards and rules and issues rulings. The Admin reviews standards and rulings and manages users and reference data. Keep mutation controls in the correct workspace.
- If there is no live sign-in, make the role workspaces testable through an explicitly labeled development-only preview. Keep preview controls and routes unavailable in production. When real authentication is assigned, enforce authorization in the server-side route and handler, including direct POST requests.
- Never put credentials, API keys, or connection strings in client code, fixtures, logs, or commits. Preserve validation errors and blockers in the final report.

## Agent workflow

1. The lead agent owns the full frontend run, task status, shared files, integration, and final report. Each worker owns one bounded task at a time and stops after implementing, checking, and reporting it.
2. Confirm the inventory and finish the shared foundation first. Then assign independent tasks in parallel if the runner supports it. Use isolated local branches or worktrees for parallel edits. If isolation is unavailable or two tasks need the same files, run those tasks sequentially.
3. Give each worker its relevant design pages, route or feature, owned files, dependencies, and acceptance checks. Keep changes inside the assigned scope. Ask the lead to coordinate any shared-file change.
4. For each task, run appropriate checks and review the diff against the Clean Code and Clean Architecture sections. Check normal and invalid inputs when applicable. Report the actual results, any unverified behavior, and one implementation detail the student can explain.
5. The lead integrates completed tasks into the current working branch, checks the integrated app, and continues through the plan in the same run. Fix recoverable issues in scope. Continue independent tasks if another task is blocked.
6. The user performs final manual acceptance. Deliver a run command, a short manual checklist, the actual local commit hashes, and the outstanding items.

## Local Git rules

- Use the repository the user initialized. Keep the current branch as the integration branch and preserve its history. Do not initialize a nested repository. If the existing repo has no commit, stage only the approved project baseline needed for worktrees and make a local baseline commit. Review precisely what is staged before that commit.
- Before committing, inspect the unstaged and staged diff, verify ignore rules, and stage only the explicit task files. Keep `bin/`, `obj/`, IDE caches, local secrets, and raw data outside commits. Leave unrelated changes and the user's index intact.
- Commit after the task passes relevant checks. Use a short English Conventional Commit message such as `feat: build investor portfolio pages`. Use the configured Git identity and hooks. Report a missing identity or failed verification instead of inventing results.
- Merge agent work locally after review and rerun relevant checks. Use one short commit per completed task where practical. Report the actual short hash and message.
- Keep Git local. Do not push, add or change a remote, create a GitHub repository, rewrite history, or discard the user's changes.

## Task handoff

Report the task ID and outcome, key files, checks and actual results, one or two discussion points, commit hash and message, and anything still blocked. The lead's final report also includes the project run command and the manual acceptance checklist from the task plan.
