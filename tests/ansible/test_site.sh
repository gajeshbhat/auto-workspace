#!/usr/bin/env bash
# Structure tests for ansible/site.yml: syntax, task inventory per play, and forbidden patterns.
# Needs the dev toolchain (./scripts/setup-dev.sh); skips cleanly without it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=tests/lib.sh
source "$ROOT/tests/lib.sh"
cd "$ROOT"

if [[ ! -x .venv/bin/ansible-playbook ]]; then
  echo "  skip (toolchain missing; run ./scripts/setup-dev.sh)"
  exit 0
fi

# list_tasks [ARGS...] -> --list-tasks output (stderr folded in)
list_tasks() { .venv/bin/ansible-playbook ansible/site.yml --list-tasks "$@" 2>&1; }

TASKS="$(list_tasks)"
# expect_task NAME -> assert a task with this exact name is listed
expect_task() { assert_contains "$TASKS" "$1" "task listed: $1"; }

r=0; .venv/bin/ansible-playbook ansible/site.yml --syntax-check >/dev/null 2>&1 || r=$?
assert_eq 0 "$r" "site.yml passes --syntax-check"

assert_contains "$TASKS" "play #1 (localhost): Check platform" "play 1 checks platform"
assert_contains "$TASKS" "play #2 (ubuntu): Provision Ubuntu workstation" "play 2 is Ubuntu"
expect_task "Assert supported platform"
expect_task "Group host by OS"

TAGGED="$(list_tasks --tags languages)"
assert_contains "$TAGGED" "Assert supported platform" "--tags keeps platform assert (always)"
assert_contains "$TAGGED" "Group host by OS" "--tags keeps group_by (always)"

# Platform assert (success criterion 2). --check --tags always runs only play 1 (assert + group_by):
# no become, no changes. With the supported list emptied, this host must be rejected.
r=0; out="$(.venv/bin/ansible-playbook ansible/site.yml --check --tags always -e '{"supported_ubuntu_versions": []}' 2>&1)" || r=$?
assert_eq "true" "$([[ $r -ne 0 ]] && echo true || echo false)" "unsupported platform fails"
assert_contains "$out" "Unsupported platform" "unsupported platform message"
r=0; .venv/bin/ansible-playbook ansible/site.yml --check --tags always >/dev/null 2>&1 || r=$?
assert_eq 0 "$r" "this host passes the platform assert"

forbidden="$(grep -rnE 'apt-key|ignore_errors|newgrp|0777' ansible/ || true)"
assert_eq "" "$forbidden" "no apt-key / ignore_errors / newgrp / 0777 in ansible/"
assert_eq "false" "$(test -e ansible/linux.yml -o -e ansible/playbooks && echo true || echo false)" "old playbooks removed"

# --- role expectations are appended below by later tasks ---

# base
expect_task "Upgrade installed packages"
expect_task "Install base packages"
expect_task "Add Flathub remote"

# vendor_repos
expect_task "Find legacy apt sources from the previous playbooks"
expect_task "Remove legacy apt sources"
expect_task "Enable foreign architectures needed by vendor repos"
expect_task "Stop Chrome from adding its own apt source"
expect_task "Stop VS Code from adding its own apt source"
expect_task "Add vendor apt repositories"
expect_task "Install vendor packages"
repos="$(cat ansible/group_vars/ubuntu.yml)"
for r in docker virtualbox winehq vscode google-chrome protonvpn github-cli mullvad hashicorp nodesource; do
  assert_contains "$repos" "- name: $r" "vendor repo defined: $r"
done
amd64_only="$(.venv/bin/python - <<'EOF'
import yaml
d = yaml.safe_load(open("ansible/group_vars/ubuntu.yml"))
print(",".join(sorted(r["name"] for r in d["vendor_repos"] if r["architectures"] == ["amd64"])))
EOF
)"
assert_eq "google-chrome,hashicorp,virtualbox,winehq" "$amd64_only" "amd64-only vendor repos"

# Structural fixes found by the first VM smoke (Task 4 step 5):
# google-chrome-stable's postinst unconditionally rewrites its own .sources file if one already
# exists, clobbering our deb822 entry on first install; reasserting after install converges it.
expect_task "Reassert vendor apt repositories that package installs may overwrite"
# group_by always reports changed (fresh in-memory inventory every run); it changes nothing on
# disk, so it must not count against the "second run is a no-op" idempotency check.
site="$(cat ansible/site.yml)"
assert_contains "$site" "changed_when: false" "Group host by OS is marked changed_when: false"

# packages
expect_task "Install apt packages"
expect_task "Install snaps"
expect_task "Install Flatpaks"
expect_task "Check which .deb packages are installed"
expect_task "Install .deb packages from vendor URLs"
data="$(cat ansible/group_vars/ubuntu.yml)"
for p in brasero deluge libreoffice simple-scan vlc lxd multipass powershell proton-pass spotify \
  com.play0ad.zeroad org.gnome.Snapshot org.localsend.localsend_app zoom \
  google-chrome localsend protonvpn gh chromium firefox mullvad-browser vagrant nodejs \
  bat calibre ocrmypdf qemu-user-binfmt smlnj tightvncserver pipx adb; do
  assert_contains "$data" "$p" "package data lists $p"
done
for gone in postman steam telegram transmission astral-uv yq balena nemotron hello-world; do
  assert_eq "" "$(grep -rn "$gone" ansible/ || true)" "dropped: $gone"
done

# docker + virtualization
expect_task "Enable and start Docker"
expect_task "Add user to the docker group"
expect_task "Install KVM and libvirt"
expect_task "Enable libvirtd socket activation"
# Ubuntu's libvirtd.service is socket-activated and exits after 120s idle (--timeout 120), so
# managing the service with state: started re-starts it (changed) on every later run.
vr_tasks="ansible/roles/virtualization/tasks/main.yml"
assert_eq "" "$(grep -nE 'name: libvirtd(\.service)?$' "$vr_tasks" || true)" "libvirtd.service is not managed directly"
assert_contains "$(cat "$vr_tasks")" "name: libvirtd.socket" "libvirtd.socket is enabled and started"
expect_task "Add user to virtualization groups"
expect_task "Check for LXD storage pools"
expect_task "Initialize LXD"
expect_task "Read VirtualBox version"
expect_task "Install the matching VirtualBox Extension Pack"

# languages
expect_task "Install Flutter desktop build dependencies"
expect_task "Read installed Go version"
expect_task "Install Go"
expect_task "Install uv"
expect_task "Install Rust (stable) with rustup"
expect_task "Install fvm"
expect_task "Install Flutter with fvm"
expect_task "Set global Flutter version"
expect_task "Install uv tools"
expect_task "Install Go tools"
tools="$(cat ansible/group_vars/ubuntu.yml)"
for t in dotrun pyright specify gauntlet gopls goimports staticcheck golangci-lint; do
  assert_contains "$tools" "bin: $t" "user tool listed: $t"
done

# ollama
expect_task "Read installed Ollama version"
expect_task "Download Ollama installer"
expect_task "Install Ollama"

# claude_code + dotfiles
expect_task "Install Claude Code"
expect_task "Install chezmoi"
expect_task "Check for an existing chezmoi source"
expect_task "Initialize dotfiles with chezmoi"
expect_task "Pull dotfiles updates"
expect_task "Read chezmoi status"
expect_task "Warn about local dotfile edits"
expect_task "Apply dotfiles"
l_claude="$(printf '%s\n' "$TASKS" | grep -n 'Install Claude Code' | head -1 | cut -d: -f1)"
l_init="$(printf '%s\n' "$TASKS" | grep -n 'Initialize dotfiles with chezmoi' | head -1 | cut -d: -f1)"
assert_eq "true" "$([[ ${l_claude:-0} -gt 0 && ${l_claude:-0} -lt ${l_init:-0} ]] && echo true || echo false)" \
  "Claude Code install precedes chezmoi init"

# --- final review fixes --------------------------------------------------------
# ev EXPR [ARGS...] -> EXPR rendered by ansible (lists/dicts as compact JSON). ARGS are extra
# ansible args, typically -e @vars.yml / -e '<json>' supplying fake registered results.
ev() {
  local ex="$1"
  shift
  .venv/bin/ansible localhost -o -m ansible.builtin.debug -a "msg='{{ $ex }}'" "$@" 2>/dev/null \
    | sed -n 's/^localhost | SUCCESS => //p' \
    | .venv/bin/python -c 'import json,sys; m=json.load(sys.stdin)["msg"]; print(m if isinstance(m, str) else json.dumps(m, separators=(",", ":")))'
}

# Legacy apt sources written by the old playbooks: apt_repository named WineHQ's
# winehq-<codename>.list (Signed-By conflicts with winehq.sources) and ppa:wfg/0ad ppa_wfg_0ad_<codename>.list.
legacy="$(.venv/bin/python - <<'EOF'
import fnmatch, yaml
pats = yaml.safe_load(open("ansible/roles/vendor_repos/vars/main.yml"))["vendor_repos_legacy_sources"]
old = ["winehq-noble.list", "winehq-noble.sources", "ppa_wfg_0ad_noble.list", "wfg-ubuntu-0ad-noble.sources",
       "docker.list", "virtualbox.list", "protonvpn-stable.list", "mullvad.list", "google-chrome.list",
       "vscode.list", "github-cli.list", "hashicorp.list", "nodesource.list"]
ours = ["docker.sources", "virtualbox.sources", "winehq.sources", "vscode.sources", "google-chrome.sources",
        "protonvpn.sources", "github-cli.sources", "mullvad.sources", "hashicorp.sources", "nodesource.sources"]
miss = [f for f in old if not any(fnmatch.fnmatch(f, p) for p in pats)]
hit = [f for f in ours if any(fnmatch.fnmatch(f, p) for p in pats)]
print("missed=%s removed_ours=%s" % (",".join(miss), ",".join(hit)))
EOF
)"
assert_eq "missed= removed_ours=" "$legacy" "legacy apt source patterns cover old files, spare ours"

# VBoxManage --version may print a vboxdrv warning banner (Secure Boot, pending reboot) first.
vbox_vars=(-e @ansible/roles/virtualization/vars/main.yml)
banner='{"virtualization_vbox_version_raw": {"stdout": "WARNING: The vboxdrv kernel module is not loaded. Either there is no module\n         available for the current kernel (6.8.0-45-generic) or it failed to\n         load. Please recompile the kernel module and install it by\n\n           sudo /sbin/vboxconfig\n\n         You will not be able to start VMs until this problem is fixed.\n7.2.4r170995"}}'
assert_eq "7.2.4" "$(ev virtualization_vbox_version "${vbox_vars[@]}" -e "$banner")" "VirtualBox version parsed past a warning banner"
assert_eq "7.2.4" "$(ev virtualization_vbox_version "${vbox_vars[@]}" -e '{"virtualization_vbox_version_raw": {"stdout": "7.2.4r170995"}}')" \
  "VirtualBox version parsed from plain output"

# Snaps: spotify and proton-pass are published for amd64 only (snap store channel-map, 2026-09-28).
snap_args=(-e @ansible/group_vars/ubuntu.yml -e @ansible/roles/packages/vars/main.yml)
assert_eq '["chromium","firefox","lxd","multipass","powershell","charmcraft","snapcraft","juju","microk8s","maas","microceph","microcloud","microovn","workshop","canonical-livepatch"]' \
  "$(ev "packages_snaps | map(attribute='name') | list" "${snap_args[@]}" -e '{"dpkg_arch": "arm64"}')" "arm64 skips amd64-only snaps"
assert_eq '["chromium","firefox","lxd","multipass","powershell","charmcraft","snapcraft","juju","microk8s","maas","microceph","microcloud","microovn","workshop","canonical-livepatch","proton-pass","spotify","data-science-stack","lxdmosaic"]' \
  "$(ev "packages_snaps | map(attribute='name') | list" "${snap_args[@]}" -e '{"dpkg_arch": "amd64"}')" "amd64 installs every snap"
# smlnj has no arm64 build on 24.04 or 26.04.
apt_args=(-e @ansible/group_vars/ubuntu.yml -e @ansible/roles/packages/vars/main.yml)
assert_eq "false" "$(ev "'smlnj' in packages_apt" "${apt_args[@]}" -e '{"dpkg_arch": "arm64"}')" "arm64 skips amd64-only apt packages"
assert_eq "true" "$(ev "'smlnj' in packages_apt and 'vlc' in packages_apt" "${apt_args[@]}" -e '{"dpkg_arch": "amd64"}')" "amd64 installs every apt package"
assert_contains "$(cat ansible/roles/packages/tasks/main.yml)" 'channel: "{{ item.channel | default(omit) }}"' "snaps honour a pinned channel"
assert_contains "$(cat ansible/roles/packages/tasks/main.yml)" 'loop: "{{ packages_snaps }}"' "snap install loops over the arch-filtered list"

# Dotfiles: never clobber an existing machine's files or git identity.
expect_task "Read the existing git user name"
expect_task "Read the existing git user email"
expect_task "Keep machine-specific git settings in ~/.gitconfig.local"
expect_task "Read chezmoi state"
expect_task "Back up existing files before chezmoi takes them over"
df_tasks="$(cat ansible/roles/dotfiles/tasks/main.yml)"
assert_eq "" "$(grep -nE -- '- --(apply|force)$' ansible/roles/dotfiles/tasks/main.yml || true)" "chezmoi init neither applies nor forces"
assert_contains "$df_tasks" "Git email={{ dotfiles_git_email }}" "chezmoi is given the resolved git email"
df_args=(-e @ansible/group_vars/all.yml -e @ansible/roles/dotfiles/vars/main.yml)
assert_eq "real@example.org" "$(ev dotfiles_git_email "${df_args[@]}" -e '{"dotfiles_git_email_current": {"config_value": "real@example.org"}}')" \
  "existing git email is kept"
assert_eq "myemail@example.com" "$(ev dotfiles_git_email "${df_args[@]}" -e '{"dotfiles_git_email_current": {"config_value": ""}}')" \
  "git email falls back to group_vars when unset"
assert_eq "Gajesh Bhat" "$(ev dotfiles_git_name "${df_args[@]}" -e '{"dotfiles_git_name_current": {"config_value": ""}}')" \
  "git name falls back to group_vars when unset"
assert_eq "Gajesh Bhat" "$(ev dotfiles_git_name "${df_args[@]}" -e '{"dotfiles_git_name_current": {"skipped": true}}')" \
  "git name falls back when the probe was skipped"
# chezmoi status: ' M' = exists, differs, chezmoi never wrote it (no entryState) -> back up before apply.
# 'MM' = edited after chezmoi wrote it (left alone; apply is skipped), ' A' = absent, ' R' = script.
df_state='{"workstation_home": "/h", "dotfiles_status": {"stdout_lines": [" M .vimrc", " M .screenrc", "MM .bashrc", " A .gitconfig", " R install.sh", " M .claude/settings.json"]}, "dotfiles_state": {"stdout": "{\"entryState\": {\"/h/.screenrc\": {}, \"/h/.bashrc\": {}}}"}}'
assert_eq '[".vimrc",".claude/settings.json"]' "$(ev dotfiles_backup_files "${df_args[@]}" -e "$df_state")" \
  "back up existing files chezmoi never wrote"


# README accuracy.
readme="$(cat README.md)"
assert_contains "$readme" "cd ~/auto-workspace && uv run ansible-playbook ansible/site.yml -K --tags languages" "README tag example is runnable"
assert_eq "" "$(grep -n "only changes what's missing" README.md || true)" "README does not claim re-runs change nothing"


# macOS support was removed (XProtect blocks the provisioning run): no macOS code paths remain.
mac_refs="$(git ls-files | grep -vE '^(docs/superpowers/|uv\.lock$|tests/)' \
  | xargs grep -nliE 'macos|darwin|homebrew|brew_|mas_apps|xcode|\butm\b|softwareupdate' 2>/dev/null || true)"
assert_eq "" "$mac_refs" "no macOS references outside tests/ and historical docs"
plays="$(.venv/bin/python -c 'import yaml; print(",".join(p["hosts"] for p in yaml.safe_load(open("ansible/site.yml"))))')"
assert_eq "localhost,ubuntu" "$plays" "site.yml has only the platform check and the Ubuntu play"

# Idempotency (found by CI): upgrade only after the vendor repos exist, so vendor packages that were
# already installed (runner images, machines set up by the old playbooks) are upgraded in run 1,
# not run 2; then re-assert repo files a package upgrade (Chrome) may rewrite.
line_of() { printf '%s\n' "$TASKS" | grep -n "$1" | head -1 | cut -d: -f1; }
l_vinst="$(line_of 'vendor_repos : Install vendor packages')"
l_upg="$(line_of 'Upgrade installed packages')"
l_reassert="$(line_of 'Reassert vendor apt repositories')"
assert_eq "true" "$([[ ${l_vinst:-0} -gt 0 && ${l_vinst:-0} -lt ${l_upg:-0} && ${l_upg:-0} -lt ${l_reassert:-0} ]] && echo true || echo false)" \
  "system upgrade runs after vendor packages and before the repo re-assert"
assert_contains "$(grep -A12 'Install .deb packages from vendor URLs' ansible/roles/packages/tasks/main.yml)" "retries:" \
  "vendor .deb downloads retry (zoom.us resets connections)"

# CI must provision every supported platform: the provision matrix covers exactly
# supported_ubuntu_versions (group_vars/all.yml, the single source of truth), on amd64 and arm64.
ci_cover="$(.venv/bin/python - <<'EOF'
import yaml
supported = yaml.safe_load(open("ansible/group_vars/all.yml"))["supported_ubuntu_versions"]
try:
    wf = yaml.safe_load(open(".github/workflows/ci.yml"))
    runners = wf["jobs"]["provision"]["strategy"]["matrix"]["runner"]
except (FileNotFoundError, KeyError, TypeError):
    runners = []
want = sorted(f"ubuntu-{v}{arch}" for v in supported for arch in ("", "-arm"))
print("ok" if sorted(runners) == want else f"matrix={sorted(runners)} want={want}")
EOF
)"
assert_eq "ok" "$ci_cover" "CI provisions every supported Ubuntu release on amd64 + arm64"
ci="$(cat .github/workflows/ci.yml 2>/dev/null || true)"
assert_eq "" "$(printf '%s\n' "$ci" | grep -nE 'uses: [^@]+@[^0-9a-f]|uses: [^@]+@[0-9a-f]{1,39}([^0-9a-f]|$)' | grep -v '\./' || true)" \
  "CI actions are pinned to full commit SHAs"
assert_contains "$ci" "contents: read" "CI token is read-only"

# macOS XProtect kills any download from Galaxy's S3 artifact storage (even plain curl), while the
# same code from GitHub is fine: every collection comes from GitHub, and installs never resolve
# dependencies from Galaxy (--no-deps; each dependency is listed explicitly).
req_sources="$(.venv/bin/python - <<'EOF'
import yaml
cols = yaml.safe_load(open("requirements.yml"))["collections"]
print(",".join(f"{c.get('type')}:{c['name'].startswith('https://github.com/')}" for c in cols))
EOF
)"
assert_eq "git:True,git:True" "$req_sources" "collections (community.general + its dependency) come from GitHub via git"
for f in install.sh scripts/setup-dev.sh scripts/test-in-vm.sh; do
  line="$(grep -h 'collection install' "$f")"
  assert_contains "$line" "--no-deps" "$f installs collections with --no-deps"
done

finish
