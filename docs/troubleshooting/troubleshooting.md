# Troubleshooting

Issues seen while building the lab.

## `docker` commands need `sudo` right after joining the group

Symptom: after `sudo usermod -aG docker creator`, `id` still does not list the `docker` group, although `getent group docker` shows `docker:x:989:creator`.

Cause: group membership is read at login. The session that ran `usermod` keeps its old groups.

Fix: log out and log in again. During the build the later `docker` commands then ran without `sudo` (see [evidence-docker.md](../evidence/evidence-docker.md)).

## SSH tunnel to the web UIs fails with `-i: command not found` or `-L: command not found`

Symptom: the `ssh ... -L ... root@10.31.0.10` command ends with `bash: -i: command not found` (first build) or `-L: command not found` (second build) and no tunnel is opened.

Cause: in the first build the first line of the multi-line command started with `#`, so bash read it as a comment and the backslash at its end did not continue it; bash then ran the next line as its own command. In both builds the command was typed in the shell of the VM itself, while the tunnel is meant to start on the admin machine.

Fix: run the command on the admin machine as one line, or with a backslash as the very last character of each continued line. The working form is in the [network plan](../network/network-plan.md).

## First image build fails: `loadgen.py` not found

Symptom: the first image build for `shop-api` stops because `loadgen.py` is not found.

Cause: `app/Dockerfile` copies `main.py` and `loadgen.py`, but `loadgen.py` was not written yet.

Fix: write `app/loadgen.py`, then build again.

## `docker compose up` refuses: undefined secret `slack_webhook_url`

Symptom: Compose refuses to start the project because the service `alertmanager` refers to a secret `slack_webhook_url` that is not defined.

Cause: the `alertmanager` service in `compose.yaml` had a reference to a secret without a matching top-level `secrets:` entry.

Fix: remove the reference from `compose.yaml`. The file in this repo has no `secrets:`; notification routing comes in a later release.

## `loadgen` logs `Connection refused` right after the start

Symptom: `docker compose logs loadgen` shows a few `request failed: <urlopen error [Errno 111] Connection refused>` lines right after the start.

Cause: `depends_on` only orders the start; `loadgen` sends its first requests before uvicorn in `shop-api` listens.

Fix: none needed. `loadgen` waits one second after a connection error and tries again; a later check shows no failed request after the first seconds (see [evidence-red-metrics.md](../evidence/evidence-red-metrics.md)).

## `docker compose logs --tail` is not accepted

Symptom: the command fails because the option is not recognised.

Cause: the option was typed with a long dash character instead of two hyphens.

Fix: type `--tail` with two plain hyphens.

## `docker compose restart grafana` says `no configuration file provided`

Symptom: `docker compose restart grafana` in the home folder ends with `no configuration file provided: not found`.

Cause: Compose looks for `compose.yaml` in the current folder; the project lives in `~/monitoring`.

Fix: run the command from `~/monitoring` (or give the file with `-f ~/monitoring/compose.yaml`).

## Grafana API answers 401 `Invalid username or password`

Symptom: `curl -s -u "admin:$GPW" "http://localhost:3000/api/search?type=dash-db"` returns `"statusCode": 401`.

Cause: the shell variable with the password was empty in that shell; it had been set in another terminal.

Fix: read the password from `.env` in the same shell before the call, without printing it. The call then returns the dashboard list.
