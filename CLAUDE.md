# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Ansible for a homelab, a VPS, Home Assistant and this Mac. Nothing deploys automatically:
a merge (including Renovate image bumps) changes nothing until a playbook is run by hand.

## Commands

Everything goes through `just` (wraps `uv run ansible-playbook`; `.env` is auto-loaded):

```bash
just install                      # galaxy roles + collections from requirements.yml
just deploy-bee-tag <tag>         # one role (or "a,b") on the home server
just deploy-hetzner-tag <tag>     # one role on the VPS
just deploy-ha                    # Home Assistant config sync (see roles/ha_config/README.md)
just deploy-mac-tag <tag>         # macOS; `just update-mac-configs` = configs only, no brew/uv
just syntax-check                 # syntax-check bee, hetzner and macos playbooks
just list-tags-bee                # / list-tags-hetzner
just secrets-{all,bee,hetzner}    # edit a sops file
```

Prefer deploying a single tag over a whole playbook. To change a container, run its role
(`pull: true` handles the image) rather than ssh + `docker` by hand.

## Hosts and playbooks

`inventory.yml` defines four hosts, one playbook each (`beelink.yml`, `hetzner.yml`, `ha.yml`, `macos.yml`):

- **bee**: home server behind CGNAT. Apps are served on `<app_subdomain>.bee.home` via the
  traefik `web` entrypoint (plain http, LAN only).
- **hetzner**: public VPS (`conformist.name`). traefik-vps with Let's Encrypt; every router
  gets the `auth-chain@file` middleware (tinyauth + CrowdSec) unless a role overrides
  `middlewares`. Role order in `hetzner.yml` matters and is commented (dns before traefik,
  vps-backup after the apps it snapshots).
- **ha**: HAOS on a Raspberry Pi, reached as `hassio` over the SSH addon (no sftp, so
  `ansible_ssh_transfer_method: piped`). `ha_config` pushes `~/dev/ha-config` and snapshots
  UI-owned files back; read its README before touching it.
- **macos**: local connection. `roles/macos/files/dotfiles/<path>` is copied to `~/.<path>`.
  A new config file must be added to both loops in `roles/macos/tasks/main.yml` (the
  directory list and the copy list). Claude Code's `~/.claude/settings.json` is built from
  `roles/macos/files/claude/settings.json` plus a JSON string in
  `host_vars/macos/secrets.sops.yaml` (work-only plugins; a string because sops leaves keys in
  plaintext). Deploy with `just deploy-mac-tag claude`.

Each host sets its own `docker_network`, `data_dir` and a `traefik_labels` template in the inventory.

## Role pattern for a containerized app

- `defaults/main.yml` sets `app_name`, `app_port`, optionally `app_subdomain`.
- Tasks `include_role: labels_generator`, which renders the host's `traefik_labels` plus an
  optional `additional_labels` list into a `labels` fact, then pass `labels: "{{ labels }}"`
  to `community.docker.docker_container`.
- Images are pinned to explicit tags (Renovate opens bump PRs); `pull: true`,
  `restart_policy: unless-stopped`, attached to `docker_network`.
- `hostname:` repeats the container's `name:` (`_` → `-`), otherwise Docker uses the
  container id and apps that show their hostname (jellyfin, dozzle) display it.
- On hetzner, containers needing the Docker API go through `docker-socket-proxy`
  (`docker_socket_proxy` var), never a mounted `docker.sock`.
- Roles are reused across hosts with play-level `vars` overrides (e.g. `homepage`, `speedtest`).

## Secrets

SOPS + age, decrypted automatically by the `community.sops` vars plugin, so any key in
`group_vars/all/secrets.sops.yaml` or `host_vars/<host>/secrets.sops.yaml` is a plain
variable. `ansible.cfg` turns on diffs for every run, so **any task that writes a secret
value must set `diff: false`**. Details: `docs/SECRETS.md`.

## Repo conventions

- `.gitignore` ignores all `*.md` except `README.md`, `docs/SECRETS.md` and this file.
  Root-level notes such as `MIGRATION.md`, `NETWORK.md` and `*-plan.md` are local scratch:
  don't commit or un-ignore them.
- `*_wg.conf` and `roles/keenetic/backups/` hold private keys or device data and stay out of git.
- Commit subject: `<role>: <what changed>`, lowercase prose
  (`traefik: drop request headers that alias managed ones`). Renovate uses `chore(deps): …`.
- Comments explain why something is the way it is (a disabled role, an ordering constraint,
  a pinned version), not what the YAML does.
