# 0003: Agent config lives in shared volumes; only transcripts reach the host

Status: accepted (2026-12-06)

## Context

Agent CLIs keep logins, settings, plugins and skills in `~/.claude` and
`~/.codex`. Signing in again in every project is tedious, and transcripts are
useful history on the host. But parts of that config are executable: hooks in
Claude's `settings.json` and MCP servers in Codex's `config.toml` are commands.
Binding the host's whole `~/.claude` or `~/.codex` read-write would let an agent
write a hook that later runs *on the host*, straight past the VM
([0001](0001-kata-vm-is-the-isolation-boundary.md)).

## Decision

Agent config is split three ways in every example config:

- **Named volumes `claude-shared` and `codex-shared`** hold logins, settings,
  plugins and skills. Every devcontainer mounts the same ones; the host never
  does. Docker seeds them from the image on first use, so the image creates
  `~/.claude` and `~/.codex` as `vscode` to get the ownership right.
- **Transcript folders** (`~/.claude/projects`, `~/.codex/sessions`) are bound
  read-write to the host, so history lines up with host sessions. Transcripts
  are data, not executable config: resuming one on the host is a
  prompt-injection risk at worst, not a code-execution path.
- **`~/.claude/CLAUDE.md`** is bound read-only, for curated instructions.

The host's `settings.json` is never bound, not even read-only: Claude writes to
it (plugins, "always allow", `/config`), and the host's hooks and permission
rules would come along.

## Consequences

The shared volumes are a trust link between devcontainers: an agent misbehaving
in one container can change hooks or plugins that run in all the others. It
can't reach the host. A project that needs to be cut off from the rest can use
per-project volumes (`claude-${devcontainerId}`) and sign in separately.

## Considered

- **Bind the whole host `~/.claude` / `~/.codex`**: the original design;
  executable config flows back to the host.
- **Per-project volumes by default**: stronger separation, but a sign-in per
  project and no shared plugins or settings.
