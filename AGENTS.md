# Repository instructions

This repository sets up a home directory on macOS and on Debian/Ubuntu Linux agent boxes with one Bash script, `dot`, and GNU Stow.

## Working rules

- Treat `home/` as a mirror of `$HOME`. For example, edit `home/.config/starship.toml` for `~/.config/starship.toml`.
- `etc/` mirrors `/etc` for the few system files `dot setup` installs as root on Linux, such as the AppArmor profiles in `etc/apparmor.d/`. Check a profile with `apparmor_parser -Q -K <file>`.
- Keep machine state, credentials, sessions, caches, and generated files out of `home/`. `op://` references are fine; resolved values are not. Add a narrow `.gitignore` rule when a tool writes runtime files beside tracked configuration.
- Keep `dot` a single, readable file. Prefer a list in `packages/` and a few plain lines over a new abstraction. It must stay bash 3.2 compatible, because macOS runs it with `/bin/bash`.
- Packages: Homebrew in `packages/bundle`, plus `bundle.personal` and `bundle.work` for profiles. apt in `packages/bundle.linux`. Linux tools that apt lacks or ships too old go in `packages/install.linux`, as one line each: `<command> <install command>`.
- Skills you write go in `home/.agents/skills/`. Install third-party skills with the skills CLI (see README) so they land in `home/.agents/.skill-lock.json`; do not commit their files. Preserve changes to that lock file, because the CLI writes it outside agent tasks.
- `.gitignore` allowlists what is published from `home/.pi/agent/`. Add a path there only after checking that Pi keeps no credentials or session data in it.
- Pi owns `~/.pi/agent/settings.json`. `templates/pi/settings.json` is only the first-run copy.
- Claude Code owns `~/.claude/settings.json`. `templates/claude/settings.json` is only the first-run copy.
- Keep `home/.pi/agent/extensions/herdr-agent-state.ts` tracked but generated. Update it with Herdr's integration installer, not by hand.
- Use asdf for runtimes. Never pin asdf itself in the repo-root `.tool-versions`.
- `dot macos` and `dot dock` change host state. Run them only when asked.

## Commits

- Use Conventional Commits.

## Verification

After changing `dot` or `scripts/`, run:

```sh
bash -n dot scripts/*.sh && shellcheck dot scripts/*.sh
```

After changing `.githooks/pre-commit` or the Gitleaks setup, run `bash tests/secret-scanning.sh`. Never silence a Gitleaks finding by allowlisting a path or rule; see README, "Secrets".
