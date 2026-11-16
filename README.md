# Claude Code skills

Personal Claude Code skills (`~/.claude/skills`).

## Restore on a new PC

```powershell
git clone https://github.com/MrSethT/claude-skills.git "$env:USERPROFILE\.claude\skills"
```

Skills reference local paths (`G:\My Drive\GSBC\...`, the Craft app installs, `%APPDATA%\FilmCraft\control.token`),
so those need to exist on the new machine too. MCP servers are configured separately in `~/.claude.json`.
