# auto-workspace

Ansible that sets up my workstation: **Ubuntu 24.04 / 26.04 LTS**.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/gajeshbhat/auto-workspace/master/install.sh | bash
```

Dry run: `… | bash -s -- --check`. Safe to re-run: it installs what's missing and upgrades system packages.
Run one part: `cd ~/auto-workspace && uv run ansible-playbook ansible/site.yml -K --tags languages` (`-K` asks for the sudo password; tags: base, repos, packages, docker, virtualization, languages, claude, ollama, dotfiles).

## What you get

- **Dev:** git, gh, vim, tmux, screen, build tools, Rust (rustup), Go + gopls/staticcheck/golangci-lint, uv + pyright/spec-kit/gauntlet, Node.js 24, Flutter (fvm), dotrun, Claude Code, Ollama
- **Containers & VMs:** Docker, KVM/libvirt, LXD, VirtualBox 7.2, Multipass, Vagrant
- **Canonical tooling:** snapcraft, charmcraft, Juju, MicroK8s, MAAS, MicroCloud/MicroCeph/MicroOVN, Workshop, LXDMosaic, Data Science Stack, Livepatch
- **Apps:** Chrome, Chromium, Firefox, Mullvad Browser, VS Code, Calibre, Spotify, VLC, LibreOffice, Proton VPN, Proton Pass, Zoom, LocalSend, Wine, 0 A.D., …
- **Dotfiles:** [chezmoi](https://chezmoi.io) from `gajeshbhat/dotfiles`, incl. Claude Code settings and plugins. Back up local edits with `dotfiles-backup`.

## Customize

Edit the lists in `ansible/group_vars/`: `ubuntu.yml` (apt, vendor repos, snaps, Flatpaks, uv and Go tools), `all.yml` (git identity, versions, dotfiles repo).

## Notes

- Log out and back in after the first run (new groups: docker, libvirt, kvm, lxd, vboxusers).
- Secure Boot: VirtualBox kernel modules need a one-time MOK enrollment prompt on reboot.
- Password prompts come from `sudo` and Ansible themselves (the script never handles it): `sudo` for git/curl if missing, then Ansible's `-K`.
- Hand-written `hashicorp.list`, `nodesource.list` and `mullvad.list` apt sources are replaced by the playbook's own; Node.js moves to 24.x.
- Machines set up by the old playbooks keep the VS Code snap and the 0 A.D. deb next to the new apt/Flatpak installs; remove them with `sudo snap remove code` and `sudo apt remove 0ad`.
- Existing dotfiles are saved as `<file>.pre-chezmoi` before the first apply; your old `~/.gitconfig` becomes `~/.gitconfig.local`, which still applies.

Developing on this repo: [docs/development.md](docs/development.md).
