# Agent tools

The setup a clone needs before a coding agent can work in it. Do these once per machine
and clone, in order. Nothing here is needed to build, test or run the app.

## One-time setup

1. **Pinned tools.** Install mise ([getting started](https://mise.jdx.dev/getting-started.html)),
   then run `mise install` in the repo.
2. **Skills.** Run `make skills`. It restores the third-party skills pinned in
   `skills-lock.json`, then copies `swiftui-specialist`, `swiftui-whats-new-27` and `xctrace`
   out of the selected Xcode. It needs Node 22.20 or later for `npx`, and Xcode 27.2. Run it
   again after updating Xcode so Apple's skills match the toolchain.
3. **Git hooks.** Run `mise exec -- lefthook install`.
4. **Superwall CLI.** Run `npm install --global superwall`, then `superwall login`. Login
   opens a browser once, keeps the session in `~/.superwall`, and installs Superwall's agent
   skills at user scope. It keeps those skills current and says when a new CLI is out
   (`superwall upgrade`); neither is pinned here because both track the live service. In CI use
   `superwall login --api-key <key>`; set `SUPERWALL_TELEMETRY_DISABLED=1` to turn off its
   usage events.
5. **MCP servers.** Start `claude` in the repo and approve the servers it lists from
   `.mcp.json`. Then run `/mcp` and sign in to Superwall, Sentry and PostHog. On Sentry's
   consent screen, leave **Triage Issues**, **Manage Projects & Teams** and **Approve
   Snapshots** unticked; they are off by default. The session can then read Sentry and start
   Seer analyses, but cannot resolve, assign or reconfigure anything. Untick **Seer** too if
   agent runs should not spend your Seer quota.
6. **Xcode tools.** In Xcode > Settings > Intelligence, under Model Context Protocol, set
   **Allow External Agents to Use Xcode Tools** to **While Xcode is Open**. Open the project
   in Xcode before you ask an agent to use it. Xcode shows an alert when an agent connects.
7. **Simulator control.** The simulator skill drives the simulator through idb, from Meta's
   Homebrew tap. Homebrew loads formulae from a third-party tap only once you trust them, and
   `idb` depends on two of them:

   ```bash
   brew trust --formula facebook/fb/idb-cli facebook/fb/idb-companion
   brew install facebook/fb/idb
   ```

8. **App Store Connect (optional, release work only).** Run `brew install asc`, then
   `asc auth login` with an App Store Connect API key. `asc` keeps credentials in the
   keychain or in an `.asc/config.json`; the repo's `.asc/` is gitignored. `asc
   install-skills` adds its release skills.

## What each tool gives an agent

- **Skills:** current guidance from Apple and others on SwiftUI, concurrency, testing,
  App Review, profiling with `xctrace`, and simulator control.
- **Superwall MCP:** reads and changes the Superwall account as the signed-in user: apps,
  products, entitlements and entitlement grants, campaigns, paywalls (publishing included),
  webhooks, users, analytics queries, raw API calls, and App Store Connect and Apple Search
  Ads through Superwall. Its tools never ask for confirmation themselves, so
  `.claude/settings.json` makes Claude ask before any tool whose name marks a change:
  create, update, delete, duplicate, publish, archive, release, retry, secret rotation,
  entitlement grants, users, App Store Connect, Search Ads and the raw write calls. The
  rules match Superwall's `<resource>_<verb>` tool names by verb, so a write tool with a verb
  they do not list would run unasked: after signing in, compare `/mcp`'s tool list with
  them, and again when the CLI adds commands.
- **Superwall CLI:** works on this machine: builds and previews paywalls, pushes versions, and
  checks the SDK integration with `superwall doctor`.
- **Sentry MCP:** looks up issues, events, stack traces and releases, and opens the issue
  behind a Sentry link.
- **PostHog MCP:** reads feature flags, events and insights, and changes flags. It is one
  `exec` tool, so a permission rule cannot tell a read from a write.
- **Xcode MCP:** renders previews, lists the issues Xcode reports, and searches Apple's
  documentation, all inside the open Xcode. Builds, tests and file edits go through `make`
  and Claude's own edit tools, where the format-and-lint hook sees every change; turn the
  bridge's build, test and file-writing tools off under Xcode > Settings > Intelligence >
  Permissions.
- **idb:** taps, swipes, types and reads the accessibility tree in the simulator.
- **asc:** manages TestFlight, metadata, signing and App Store submissions.

## Make targets for agent work

`make help` lists every target. These are the ones an agent reaches for between edits:

- `make unit ONLY=ScaffoldTests/HomeViewModelTests` runs one suite (`<target>/<type name>`)
  in seconds. `make quick` is still the check after each change.
- `make feature NAME=Journal` writes `Features/Journal/` with a view, view model, view state,
  model, repository protocol and implementation, and their tests, all following AGENTS.md.
  `LAYERS=domain,data` limits it to those layers. It prints what it leaves to you: the
  container registration, the `AnalyticsScreen` case and the route.
- `make shots` screenshots first-run onboarding, Home and Settings at the default and the
  largest accessibility text size into `.shots/`, for the agent to read. `APPEARANCE=dark`
  takes them in dark mode. They are for review; nothing compares pixels.
- `make strings` fails when the string catalog has an untranslated or stale key. `make lint`
  runs it too.

The project's `verify` skill (`.claude/skills/verify/`) runs these before a commit and checks
the rules SwiftLint cannot see.

## Parallel work

- **One feature per session, each in its own worktree.** Start it with `claude -w <name>`,
  which checks out a branch under `.claude/worktrees/<name>`. Run `make skills` once in the new
  worktree: restored skills are gitignored, so it starts without them.
- **One simulator.** Every checkout tests on the same `iPhone 17`, so two sessions running
  `make unit`, `make test` or `make shots` at once install over each other. Let one finish
  first; formatting, linting and editing run in parallel safely.
- **Review before merging.** Run `/code-review` on the branch in a fresh session, then
  `make check`, before it merges.

## Keeping a session vendor-silent

The app contacts no vendor without `Config/Secrets.xcconfig`. The agent's MCP servers are a
separate question:

- In an interactive session, Claude Code connects to a server in `.mcp.json` only after you
  approve it. A server you decline or leave pending is not contacted.
- `claude -p` and the Agent SDK connect every server in `.mcp.json` without asking, whether or
  not you approved it. An unsigned-in server is still contacted: it answers that sign-in is
  required. For a headless run that must stay silent, pass `--strict-mcp-config`, which loads
  only servers named with `--mcp-config`.
- To turn a server off for yourself in every session, list it under
  `disabledMcpjsonServers` in `.claude/settings.local.json`.
- The `Read` deny rules in `.claude/settings.json` stop Claude's file tools and plain `cat`,
  not a recursive `grep` or a script that opens the file itself. Keep real keys out of a
  clone you hand to an unattended agent.
- `make skills` fetches the pinned skills from npm and GitHub with the skills CLI's
  telemetry turned off.
