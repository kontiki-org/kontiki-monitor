# Deployment — embedded stack (kontiki-monitor)

Headless Kontiki alerting: Registry → **kontiki-monitor** → `alert.normalized` → Boomerang (subscriptions / email via MailHog).

Owned by the **kontiki-monitor** repo. Boomerang has no knowledge of this stack.

## Prerequisites

- Docker Compose
- Network access to PyPI (`kontiki`, `boomerang-subscription`, `boomerang-alert-engine`, `boomerang-email-notifier`, `boomerang-contracts`)

No sibling `../boomerang` checkout is required.

## Start / stop

From this repo:

```bash
make stack-up
make stack-down
```

Images:

| Image | Source |
|---|---|
| `kontiki-monitor:local` | this repo `Dockerfile` (`kontiki>=2.8.0,<3.0.0`, `boomerang-contracts>=2.0.0,<3.0.0`) |
| `kontiki-monitor-boomerang:local` | `Dockerfile.boomerang` (`boomerang-subscription==1.1.0`, `boomerang-email-notifier==1.1.0`, `boomerang-alert-engine==1.0.0`, `kontiki>=2.6.0,<3.0.0`) |
| `kontiki-monitor-registry:local` | `Dockerfile.kontiki-registry` (`kontiki>=2.6.0,<3.0.0`) |

Liveness probes use registry `GET /live/<service_name>` (Kontiki 1.3+), including `GET /live/ServiceRegistry` for the registry itself.

## What runs

| Service | Role |
|---|---|
| lavinmq | bus (`cloudamqp/lavinmq:2.11.1`, AMQP `:5672`, management `:15672`, `guest` / `guest`) |
| kontiki-registry | Kontiki registry |
| kontiki-monitor | Registry events + fleet → `alert.normalized` |
| subscription-service | YAML subscriptions (Boomerang) |
| alert-engine-service | notification dispatch (Boomerang) |
| email-notifier-service | email (MailHog locally) |
| demo-app-service | demo Kontiki app (`make demo-app-degrade`) |
| mailhog | SMTP demo (`:8025`) |

## Configure

- Fleet / poll: `config/default.yaml`, `config/embedded.yaml`
- Subscriptions / endpoints (YAML-only): `stack/subscription.yaml`, `stack/email_notifier.yaml`

## Demo

```bash
make stack-up
make demo-app-degrade
# MailHog UI → http://127.0.0.1:8025
make demo-app-recover
```

`make demo-app-*` calls `demo_app.cli` from this repository. The RPC reaches `demo-app-service` over AMQP on `localhost:5672`.

The sandbox subscription routes a `degraded` state change to `email.oncall` (visible in MailHog).
