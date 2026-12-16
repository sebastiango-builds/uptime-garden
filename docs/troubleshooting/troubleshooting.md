# Troubleshooting

Issues seen while building the lab.

## `docker` commands need `sudo` right after joining the group

Symptom: after `sudo usermod -aG docker creator`, `id` still does not list the `docker` group, although `getent group docker` shows `docker:x:989:creator`.

Cause: group membership is read at login. The session that ran `usermod` keeps its old groups.

Fix: log out and log in again. During the build the later `docker` commands then ran without `sudo` (see [evidence-docker.md](../evidence/evidence-docker.md)).

## SSH tunnel to the web UIs fails with `-i: command not found`

Symptom: the multi-line `ssh ... -L 3000:10.31.0.7:3000 -L 9090:... -L 9093:... root@10.31.0.10` command ends with `bash: -i: command not found` and no tunnel is opened.

Cause: the first line started with `#`, so bash read it as a comment and the backslash at its end did not continue it; bash then ran the next line (starting with `-i`) as its own command. The command was also typed in the shell of the VM itself, while the tunnel is meant to start on the admin machine.

Fix: run the command on the admin machine, without a leading `#`, with a backslash as the very last character of each continued line, or as one line. The tunnel itself is still not proven (see the [network plan](../network/network-plan.md)).
