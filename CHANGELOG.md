# Changelog

## [kontiki-monitor/4.1.0] - 2026-12-11

- Breaking config: `app.observer.analysis.auto.cron` and `prompt` move under `auto.scheduled` (`enabled` defaults to true). `auto.on_incident` (default false) starts a journal reading on a new exception fingerprint and on entry into `degraded` or `down`. The `alert.normalized` payload is unchanged.

## [kontiki-host/1.1.0] - 2026-12-11

- Breaking config: `app.host.filesystems` → `app.host.monitored_filesystems`; `app.host.disk` → `app.host.alerting.disk`.
- Filesystem inspection under `app.host.inspection`: RPCs `list_path`, `disk_top`, `read_file`, `search` with independent `disk_usage_paths` / `browse_paths` allowlists and `list_path_max_entries` (default 100).

## [kontiki-host/1.0.0] - 2026-12-10


- First independent release. PyPI package `kontiki-host` and image `ghcr.io/kontiki-org/kontiki-host:1.0.0`. Not bundled with the `kontiki-monitor` package.
- Requires Kontiki `>=2.8.0,<3.0.0`.
- Disk alerts under `app.host.disk`. Host and Docker readings and investigation RPCs (`summary`, `series`, `containers`, `container_summary`, `container_series`, `container_events`, `container_inspect`, `process`, `zombie_processes`). Process gauges `process_count` and `zombie_count`.
- Drops `host-check-service` / `kontiki_host_check`. Published `host-check-service` images remain historical.

## [kontiki-monitor/4.0.0] - 2026-12-08

- Requires Kontiki `>=2.8.0,<3.0.0`.
- Configuration lives under `app.monitor`. The key `kontiki_monitor` is not read. An unknown key under `app.monitor` prevents startup.
- Optional `app.observer`: registry readings (`census`, `exceptions`, `flows`, `flow`, `failed_queues`), log readings when `logs` is set, and an analysis journal (`analyze`, `refine`, `list_reports`, `get_report`, `delete_report`, scheduled `auto`) when `analysis` is set. The AI peer is `kontiki.peers.ai`.
- Silences are RPC (`add_silence`, `clear_silence`, `list_silences`). The service does not serve HTTP.
- Adds `kontiki-host` in this repository (released separately as `kontiki-host/1.0.0`).
- Drops `host-check-service` / `kontiki_host_check` from this tree.

## [kontiki-monitor/3.1.0] - 2026-12-02

- Requires Kontiki `>=2.6.0,<3.0.0`.
- The configuration key is `kontiki_monitor`. `kontiki-monitor` is not a configuration key. An unknown key under `kontiki_monitor` prevents startup.
- `expected_services` `min_active` below 1 prevents startup.

## [host-check-service/1.1.0] - 2026-12-02

- Requires Kontiki `>=2.6.0,<3.0.0`.
- The configuration key is `host_check`. `host-check` is not a configuration key. An unknown key under `host_check` prevents startup.

## Repository — 2026-12-02

- The embedded demo stack and `make run-amqp` use LavinMQ 2.11 (`cloudamqp/lavinmq:2.11.1`). AMQP on port 5672, management UI on 15672 (`guest` / `guest`).
- Boomerang services install from PyPI: `boomerang-subscription` `1.1.0`, `boomerang-email-notifier` `1.1.0`, `boomerang-telegram-notifier` `1.1.0`, `boomerang-alert-engine` `1.0.0`. The registry image requires Kontiki `>=2.6.0,<3.0.0`.

## Repository — 2026-10-10

- Each service README lists that service's configuration keys. Removes
  `docs/configuration.md` and `docs/kontiki-monitor-config.example.yaml`.

**Repository releases stop at 2.1.1. Each service is released as an image**
(`kontiki-monitor/3.0.0`, `host-check-service/1.0.0`).

## [2.1.1] - 2026-10-08

- `sentinel_unreachable` attributes use `sentinel_url` (not `url`), so notifiers
  do not render a Details link from the heartbeat endpoint. Catalog criterion
  renamed accordingly.
- Registry `service_version` for `kontiki-monitor` and `host-check-service`
  follows the `kontiki-monitor` package version (was hardcoded `0.1.0`).

## [2.1.0] - 2026-10-07

- **New** Optional sentinel heartbeat (`kontiki-monitor.sentinel`): empty POST after a
  successful Registry `get_services`. Three failed POSTs open
  `sentinel_unreachable`; a success recovers it. Listed in `list_open_alerts`.
- Ops stack image: `kontiki-boomerang` `>=2.1.0,<3.0.0` (notifier sentinel /
  `app.sentinel`).

## [2.0.0] - 2026-09-29

Breaking upgrade to Kontiki 2.0 (JSON-only AMQP, AMQP headers without the
`kontiki_` prefix, `ActivityTracker`); no change to the monitor's own surface
(services, RPC, HTTP, alert contracts). Development status: Beta.

- Requires Kontiki `>=2.0.0,<3.0.0` (JSON-only AMQP, Pydantic models serialized
  via `model_dump(mode="json")` on the bus, `AmqpDisconnectedError` unchanged for
  the monitor) and RabbitMQ `>=4.3` (quorum queues). Compose image
  `rabbitmq:3.13-management` → `4.3-management`.
- Ops stack logging consolidated under `logging.directory: /data` with a
  `RotatingFileHandler` (Kontiki file naming `{service_name}-{short_instance_id}.log`);
  per-service `logging.handlers.file.filename` entries removed. Registry logs move
  from `./logs` to `./data` (registry container now mounts `./data:/data`).
- Registry stack config: `event_tracker.*` keys → `activity_tracker.*`.
- Ops stack image: `kontiki-boomerang` `>=2.0.0,<3.0.0` with
  `boomerang-contracts` `>=2.0.0,<3.0.0`. Stack subscriptions use the flat
  rule-id map (`category` / `event_type` / `criteria` / `endpoints`); nested
  audience → rule / `status` / `subscription.rule` / `all_of` removed.

## [1.0.0] - 2026-09-13

- First stable release.
- Requires `boomerang-contracts` `>=1.0.0,<2.0.0`. Ops stack image:
  `kontiki-boomerang` `>=1.0.0,<2.0.0`.
- Persist alert silences to JSON (`kontiki-monitor.silences_path`, default
  `silences.json`). Load at setup; write after every add/clear; missing file is
  empty; invalid file fails fast.
- RPC `list_open_alerts` on `kontiki-monitor` and `host-check-service`: returns
  the in-memory open `NormalizedAlert` snapshots (fleet / exception fingerprints
  / disk), sorted by `alert_id`. No HTTP; not persisted across restart.

## [0.4.0] - 2026-09-12

- Requires Kontiki `>=1.12.0`. Skip `alert.normalized` publish when Messenger
  raises `AmqpDisconnectedError` (warning only; no Registry exception feedback
  loop on stack restart). Same guard on registry handlers, fleet poll, and
  host-check disk poll.
- Fingerprint `registry.exception.recorded` into open/recover `exception_recorded`
  edges (`alert_id` `exception:{service}:{hash}`, `attributes.resolution`).
  Config: `exception_recover_after_seconds` (default 300).

## [0.3.0] - 2026-07-24

- Requires Kontiki `>=1.5.0`. Demo-app `@degraded_on` returns `(True, reason)`;
  CLI `degrade --reason` (default: `demo degrade requested`).
- `kontiki-monitor` maps `registry.instance.status_changed.reason` into
  `attributes.reason` (catalog criterion on `instance_state_changed`); alert
  `body` matches `title` so notifiers do not repeat the same facts under Message.
- Ops stack: `kontiki-boomerang` `>=0.4.0,<0.5.0` (structured HTML email aligned
  with Telegram).
- Stack logging format includes `%(flow_id)s` (Kontiki >= 1.5.0) in
  `stack/common.services.yaml` and `stack/common.docker.yaml`.

## [0.2.0] - 2026-07-23

- Demo workload owned here: `testing/demo_app` (`kontiki-demo-app`), Compose
  image `kontiki-monitor:local`, Makefile targets via local CLI
  (`demo-app-raise-exception` included).
- Ops stack: `kontiki-boomerang` `>=0.3.1,<0.4.0`; Telegram
  `app.telegram.category_icons` (`kontiki.registry`) in
  `stack/telegram_notifier.yaml`.
- Docs: `docs/configuration.md` and
  `docs/kontiki-monitor-config.example.yaml`.

## [0.1.0] - 2026-07-22

Initial public release.

- `kontiki-monitor`: Registry fleet expectations and bus lifecycle events →
  `alert.normalized` (silences via RPC/HTTP).
- `host-check-service`: per-host disk occupation (warning/critical) and
  unavailable paths → `alert.normalized`.
- Requires Kontiki `>=1.4.0` (registration `group`). Ops stack services set
  `kontiki.registration.group: platform` in their own YAML; `demo-app` keeps
  the default `business` (kontiki-tui defaults to the business view).
- Embedded Compose stack (Registry, Boomerang notifiers, demo-app, MailHog).
- Dev dependency `kontiki-tui>=0.2.0`; `make tui` for optional stack observation.
- Behave integration suites for monitor and host-check.
