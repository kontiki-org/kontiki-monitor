# kontiki-monitor

> **Part of the Kontiki suite** — a compact open-source stack for startups and
> small teams that need ops without the heavy stack.
>
> Full suite overview → https://kontiki-org.github.io/


Kontiki-monitor watches a Kontiki platform and raises alerts.
[Boomerang](https://github.com/kontiki-org/boomerang) delivers them (email, …).

## Services

This repository is a monorepo. Each service is released as its **own PyPI package** and **own GHCR image**.

| Service | Role | Package | Image |
|---|---|---|---|
| [kontiki-monitor](src/kontiki_monitor/README.md) | A service missing or short of active instances. An instance that registers, leaves, or changes state. The first sight of an exception, recovered after a quiet period. Three failed sentinel heartbeats. Registry, log, and analysis readings of the mesh, including a reading on a new exception or on entry into degraded or down. | [`kontiki-monitor`](https://pypi.org/project/kontiki-monitor/) | `ghcr.io/kontiki-org/kontiki-monitor:4.1.0` |
| [kontiki-host](src/kontiki_host/README.md) | Disk occupation alerts. Host and Docker readings on the monitor's `since` / `until` window. On-demand filesystem inspection (usage and browse allowlists). | [`kontiki-host`](https://pypi.org/project/kontiki-host/) | `ghcr.io/kontiki-org/kontiki-host:1.1.0` |

```bash
pip install kontiki-monitor
pip install kontiki-host
```


| Images | Kontiki |
|--------|---------|
| `kontiki-monitor` `4.1.0`, `kontiki-monitor` `4.0.0`, `kontiki-host` `1.1.0` | `>=2.8.0,<3.0.0` |
| `kontiki-monitor` `3.1.0`, `host-check-service` `1.1.0` | `>=2.6.0,<3.0.0` |
| `kontiki-monitor` `3.0.0`, `kontiki-monitor` `1.0.0`, `host-check-service` `1.0.0` | `>=2.0.0,<3.0.0` |

Boomerang runs from its own images. [`boomerang-contracts`](https://pypi.org/project/boomerang-contracts/) `>=2.0.0,<3.0.0` is the pip install for code that emits alerts.

Each service README lists its keys. A Registry and an AMQP broker sit beside the processes, as for any other Kontiki service.

## Try it

Docker Compose runs a demo app, the monitor, Boomerang, and a local mailbox (MailHog on `http://127.0.0.1:8025`).

```bash
make stack-up
make demo-app-degrade
# MailHog UI → http://127.0.0.1:8025
make demo-app-recover
make stack-down
```
