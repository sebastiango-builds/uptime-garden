# Evidence: docker

This page shows that Docker CE with the Compose plugin is installed from the official Docker apt repository on `uptimegarden-n` and that the engine works.

## Claims covered

| # | claim |
|---|---|
| 1 | Docker CE 29.10.2, Compose plugin v5.8.1, containerd v2.4.3, buildx v0.39.1 |
| 2 | Docker installed from the official Docker apt repo with a signed keyring |
| 3 | Docker service enabled and running |
| 4 | Work user `creator` is in the `docker` group |
| 5 | `hello-world` runs, the engine works |

## Setup

- Host: `uptimegarden-n` (Debian 13 trixie, KVM guest).
- Test date: 2026-12-12.
- How it was run: commands typed by hand during the build; the output is a plain text excerpt of the terminal log of the build, no extra script.
- Rights: user `creator`; `sudo` only for the apt steps (keyring folder, apt source, `apt update`, `apt install`) and `usermod`; the Docker commands run without `sudo` through the `docker` group.

## Result summary

PASS: every claim above is shown directly by the output.

## Explanation of the output

Output file: [outputs/docker-output.txt](outputs/docker-output.txt). The sections are named by the command that starts them.

1. `systemctl status docker`: the unit is `loaded ... enabled` and `active (running)`, the main process is `dockerd` with the containerd socket. Proves claim 3.
2. `id` and `getent group docker`: `getent` returns `docker:x:989:creator`, so `creator` is a member of the group (claim 4). The `id` lines before and after do not list `docker` yet, because the login session was opened before the group change; a new login picks it up. The later `docker` commands in this file and in the monitoring-stack output run without `sudo`, which shows the membership works in practice.
3. `docker run --rm hello-world`: the daemon pulls the image, starts a container and prints `Hello from Docker!`. Proves claim 5.
4. `docker version && docker compose version && docker buildx version`: client and server are `Docker Engine - Community` 29.10.2, containerd v2.4.3, runc 1.5.3, `Docker Compose version v5.8.1`, buildx v0.39.1. Proves claim 1.
5. Install part (`/etc/apt/keyrings`, `docker.sources`, `apt update`, `apt install`): the key file `/etc/apt/keyrings/docker.asc` exists (owned by root), the apt source `/etc/apt/sources.list.d/docker.sources` points to `https://download.docker.com/linux/debian`, suite `trixie`, component `stable`, with `Signed-By: /etc/apt/keyrings/docker.asc`; `cat -A` shows the file has clean line ends. `apt update` fetches `InRelease` and the package list from `download.docker.com`, and `apt install` installs `docker-ce`, `docker-ce-cli`, `containerd.io`, `docker-buildx-plugin` and `docker-compose-plugin`. Proves claim 2.

## Limitations

- The excerpt does not show how the key file was downloaded or its fingerprint; it shows only that the file exists and that the apt source requires it.
- The `apt install` output is shortened: it shows the package list, not every `Setting up` line. The installed versions come from section 4.
- `hello-world` proves that the engine can pull and run a container, nothing about the monitoring stack (see the monitoring-stack evidence).
- No hardening of the Docker daemon (rootless mode, `daemon.json`, log limits) is claimed or shown.
