# Network plan

Lab addresses, kept in the repo on purpose (lab only). The 10.x addresses are private lab addresses that are reachable only through a VPN and SSH, which is why they are shared here. The address of the outer host is not shown as it really is.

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
| 9100/tcp | node-exporter | no | only inside the Compose network (Prometheus) |

Inside the Compose network the services reach each other by service name: Prometheus scrapes `alertmanager:9093`, `grafana:3000`, `node-exporter:9100` and itself on `localhost:9090`; Grafana queries `http://prometheus:9090`.

## Access path

The path from the admin side is an SSH tunnel over the jump host 10.31.0.10 that forwards the local ports 3000, 9090 and 9093 to 10.31.0.7. Then the UIs open as `http://localhost:3000` (Grafana), `http://localhost:9090` (Prometheus) and `http://localhost:9093` (Alertmanager) on the admin machine.

Grafana, Prometheus and Alertmanager were opened successfully in the browser through SSH port forwarding (the lab runs nested in Proxmox). The first try of the tunnel command failed because of a typo (see [troubleshooting](../troubleshooting/troubleshooting.md)).

## Firewall

Unknown. The build log shows no firewall setup, and a later read-only check could not read the rules (no passwordless sudo). Nothing proves a filter in front of the published ports.
