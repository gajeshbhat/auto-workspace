# Development

```bash
./scripts/setup-dev.sh         # uv toolchain, collections, git hooks (no sudo)
uv run pre-commit run -a       # yamllint, ansible-lint (production), shellcheck, shell tests
tests/run.sh                   # shell + playbook structure tests
scripts/test-in-vm.sh --release 26.04   # real run + idempotency check in a Multipass VM
scripts/test-in-vm.sh --workshop        # same, in a Workshop container: no VM, but shares the host kernel
```

Never run `ansible/site.yml` or `install.sh` for real on your own machine while developing; use the VM script.

## Layout

- `ansible/site.yml` – checks the platform, then runs the Ubuntu play
- `ansible/group_vars/` – all app lists and versions (data)
- `ansible/roles/` – base, vendor_repos, packages, docker, virtualization, languages, claude_code, ollama, dotfiles

## Add an app

Add one line to the matching list in `ansible/group_vars/ubuntu.yml` (a new vendor apt repo is one `vendor_repos` entry). With Claude Code: `/add-app <name>`. Then lint and open a PR.

## CI

`.github/workflows/ci.yml` runs lint on every push/PR, and real provisioning (twice; the second run must change nothing) on every supported Ubuntu release, amd64 and arm64 - on PRs, master, weekly and on demand. Supporting a new release = add it to `supported_ubuntu_versions` and the CI matrix in one commit (a test enforces it).

## Dotfiles

Managed by chezmoi from `gajeshbhat/dotfiles`. `dotfiles-backup` pushes local edits (including `~/.claude/settings.json`). The playbook never overwrites locally edited dotfiles; it warns instead. Files it would replace for the first time are saved as `<file>.pre-chezmoi`, and an existing `~/.gitconfig` moves to `~/.gitconfig.local` (still included).

## Tool versions

Pinned in `pyproject.toml`/`uv.lock` and `requirements.yml`; bump with `uv add --dev <tool>==<ver>` and commit the lock.
