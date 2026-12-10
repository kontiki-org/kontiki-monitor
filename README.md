# kontiki-monitor

> **Part of the Kontiki suite** — a compact open-source stack for startups and
> small teams that need ops without the heavy stack.
>
> Full suite overview → https://kontiki-org.github.io/


Kontiki-monitor watches a Kontiki platform and raises alerts.
[Boomerang](https://github.com/kontiki-org/boomerang) delivers them (email, Telegram, …).

## Services

This repository is a monorepo. Each service is released as its **own PyPI package** and **own GHCR image**.

| Service | Role | Package | Image |
|---|---|---|---|
| [kontiki-monitor](src/kontiki_monitor/README.md) | A service missing or short of active instances. An instance that registers, leaves, or changes state. The first sight of an exception, recovered after a quiet period. Three failed sentinel heartbeats. Registry, log, and analysis readings of the mesh. | [`kontiki-monitor`](https://pypi.org/project/kontiki-monitor/) | `ghcr.io/kontiki-org/kontiki-monitor:4.0.0` |
| [kontiki-host](src/kontiki_host/README.md) | Disk occupation alerts. Host and Docker readings on the monitor's `since` / `until` window. | [`kontiki-host`](https://pypi.org/project/kontiki-host/) | `ghcr.io/kontiki-org/kontiki-host:1.0.0` |

```bash
pip install kontiki-monitor
pip install kontiki-host
```

The full `kontiki-host` contract is in [docs/kontiki-host.md](docs/kontiki-host.md).

| Images | Kontiki |
|--------|---------|
| `kontiki-monitor` `4.0.0`, `kontiki-host` `1.0.0` | `>=2.8.0,<3.0.0` |
| `kontiki-monitor` `3.1.0`, `host-check-service` `1.1.0` | `>=2.6.0,<3.0.0` |
| `kontiki-monitor` `3.0.0`, `kontiki-monitor` `1.0.0`, `host-check-service` `1.0.0` | `>=2.0.0,<3.0.0` |

Boomerang runs from its own images. [`boomerang-contracts`](https://pypi.org/project/boomerang-contracts/) `>=2.0.0,<3.0.0` is the pip install for code that emits alerts.

Each service README lists its keys. A Registry and an AMQP broker sit beside the processes, as for any other Kontiki service.

Publish a release with `make publish-kontiki-monitor VERSION=x.y.z` or `make publish-kontiki-host VERSION=x.y.z` (tag `service/version` → image + PyPI).

## Try it

Docker Compose runs a demo app, the monitor, Boomerang, and a local mailbox (MailHog on `http://127.0.0.1:8025`). Telegram is optional: [bot token and chat id](docs/DEPLOYMENT_EMBEDDED.md#telegram).

```bash
make stack-up
make demo-app-degrade
```

<p align="center">
  <img src="./assets/telegram-demo-app-degraded.png" alt="Telegram notification when demo-app-service goes degraded" width="420">
</p>

```bash
make demo-app-recover
make stack-down
```

What the stack runs, and how to point it at your own chat: [docs/DEPLOYMENT_EMBEDDED.md](docs/DEPLOYMENT_EMBEDDED.md).
