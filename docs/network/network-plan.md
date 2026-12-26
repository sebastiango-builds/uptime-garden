# Network plan

Lab addresses, kept in the repo on purpose (lab only). The 10.x addresses are private lab addresses that are reachable only through a VPN and SSH (lab design, not tested from outside), which is why they are shared here. The address of the outer host is not shown as it really is.

## VM interfaces

Host `uptimegarden-n` (Proxmox VMID 3107).

| interface | address | role |
|---|---|---|
| eth0 | 10.31.0.7/24 | lab network 10.31.0.0/24, also the network of the jump host 10.31.0.10 |
| eth1 | 10.71.1.7/24 | lab network 10.71.1.0/24, default route via 10.71.1.1 (from a later check) |
| docker0 | 172.17.0.1/16 | default Docker bridge |
| Compose bridge | 172.18.0.1/16 | default network of the Compose project `monitoring` |

## Ports

| port | service | published on the host | reached from |
|---|---|---|---|
| 3000/tcp | Grafana | yes, `0.0.0.0` and `[::]` | host and both VM networks (firewall unknown) |
| 9090/tcp | Prometheus | yes, `0.0.0.0` and `[::]` | host and both VM networks (firewall unknown) |
| 9093/tcp | Alertmanager | yes, `0.0.0.0` and `[::]` | host and both VM networks (firewall unknown) |
| 8000/tcp | shop-api | yes, `0.0.0.0` and `[::]` | host and both VM networks (firewall unknown) |
| 9100/tcp | node-exporter | no | only inside the Compose network (Prometheus) |

`loadgen` publishes no port. In this release no port was added. Inside the Compose network the services reach each other by service name: Prometheus scrapes `shop-api:8000`, `alertmanager:9093`, `grafana:3000`, `node-exporter:9100` and itself on `localhost:9090`; `loadgen` sends its requests to `http://shop-api:8000`; Grafana queries `http://prometheus:9090`.

## Outgoing connection

Alertmanager opens a connection to Slack (incoming webhook) when an SLO alert starts or ends. The URL is a secret and is only in the file `monitoring/secrets/slack_webhook_url` on the host. Alertmanager counted 7 notifications (2 tests before the error burst, 5 for the burn-rate alerts) and no failed one (see [evidence-slack-notification.md](../evidence/evidence-slack-notification.md)). No connection from Slack to the VM is needed.

`--web.external-url` in `compose.yaml` uses 10.81.0.2, which is not an address of this VM. It is used for the links in alerts and messages; these links were not tested.

## Access path

The web UIs are reached from the admin machine through an SSH tunnel over the jump host 10.31.0.10. The command runs on the admin machine, not in the VM, as one line (Prometheus on the local port 9095):

```bash
ssh -L 3000:10.31.0.7:3000 -L 9095:10.31.0.7:9090 -L 9093:10.31.0.7:9093 root@10.31.0.10
```

Then the UIs open as `http://localhost:3000` (Grafana), `http://localhost:9095` (Prometheus) and `http://localhost:9093` (Alertmanager). Add `-i` with your key file if the jump host needs it.

Grafana, Prometheus and Alertmanager were opened successfully in the browser through SSH port forwarding (the lab runs nested in Proxmox); the RED queries were read this way. A first attempt failed because it was typed in the VM (see [troubleshooting](../troubleshooting/troubleshooting.md)).

## Firewall

Unknown. The build logs show no firewall setup, and a later read-only check could not read the rules (no passwordless sudo). Nothing proves a filter in front of the published ports.
