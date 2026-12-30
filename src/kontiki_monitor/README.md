# kontiki-monitor

kontiki-monitor watches a Kontiki registry and publishes `alert.normalized`. The same process reads the mesh: a registry period, service logs, and an optional analysis journal.

A service missing from the fleet, or short of active instances, opens `expected_service_missing` or `insufficient_active_instances`. An instance that registers, leaves, or changes state opens `instance_registered`, `instance_unregistered`, or `instance_state_changed`. The first sight of an exception fingerprint opens `exception_recorded`; a quiet period recovers it. Three failed sentinel heartbeats open `sentinel_unreachable`.

Framework options (`kontiki.*`) are documented with Kontiki. Restart the service after a YAML change. An unknown key under `app.monitor` or `app.observer` prevents startup.

## `app.monitor`

| Key | Default | Description |
|-----|---------|-------------|
| `app.monitor.category` | `kontiki.registry` | Alert category on `alert.normalized`, and in the subscription catalog. |
| `app.monitor.poll_interval_seconds` | *(required)* | Seconds between the fleet poll and the exception-fingerprint recover sweep. Shipped configs use `30`. |
| `app.monitor.alert_ttl_hours` | unset | TTL hours written on `expires_at`. Omit or null leaves alerts without an expiry. |
| `app.monitor.expected_services` | `{}` | Fleet expectations. An empty map leaves the fleet poll off. Lifecycle and exception alerts still run. |
| `app.monitor.exception_recover_after_seconds` | `300` | Quiet seconds before `exception_recorded` is published again with `resolution=recovered`. |
| `app.monitor.silences_path` | `silences.json` | JSON file of silences, in the process directory. A missing file is an empty set. A corrupt file fails setup. |
| `app.monitor.sentinel` | unset | External heartbeat. Omit the block and no POST runs. |

```yaml
app:
  monitor:
    category: kontiki.registry
    poll_interval_seconds: 30
    expected_services:
      my-api-service:
        min_active: 1
```

RPC `list_open_alerts` returns the open fleet, exception, and sentinel snapshots, sorted by `alert_id`. In memory only.

Lifecycle events map one-to-one onto `alert.normalized`. `registry.exception.recorded` is fingerprinted on `(service_name, exception_type, message)`. The first sight opens `alert_id` `exception:{service}:{short_hash}` with `attributes.resolution=open`. Repeats while that alert is open stay quiet. After `exception_recover_after_seconds` the same `alert_id` recovers.

When `publish` raises `AmqpDisconnectedError`, that `alert.normalized` attempt is skipped.

Silences are runtime state under `silences_path`. `add_silence` and `clear_silence` take a `service_name`. `list_silences` returns the set, sorted by `service_name`. They are kept across restarts. While a service is silenced, the fleet poll drops its open state without a recover, and lifecycle events for that service are not published. Clear is explicit.

### `app.monitor.expected_services`

Map of Registry service name → spec.

| Field | Required | Description |
|-------|----------|-------------|
| *(key)* | yes | Exact Registry service name. |
| `min_active` | no | Minimum instances with `status: active`. Default `1`. A value below 1 prevents startup. |

A missing service emits `expected_service_missing`. Too few active instances emit `insufficient_active_instances`. Each edge is published once.

### `app.monitor.sentinel`

When the block is present, a task calls Registry `get_services` and, only if that call returns, POSTs an empty body to `url` with `Authorization: Bearer {token}`. The client timeout is 10 seconds. A 2xx status is success. Any other status, a connection error, or a timeout is a failed POST. A failed `get_services` does not POST and does not count as a failed POST.

| Key | Default | Description |
|-----|---------|-------------|
| `url` | *(required)* | Heartbeat URL. |
| `token` | *(required)* | Bearer token on each POST. |
| `interval_seconds` | `60` | Minimum seconds between POSTs. |

Three consecutive failed POSTs publish `sentinel_unreachable` once (`alert_id` `sentinel:unreachable`, severity `critical`, `attributes.resolution=open`, `attributes.sentinel_url` set to `url`). Further failures stay quiet. A successful POST before the third failure clears the streak. The first success while the alert is open publishes the same `alert_id` at severity `low`, with `attributes.resolution=recovered`. The subscription catalog exposes criterion `sentinel_url` (`eq`, `contains`).

```yaml
app:
  monitor:
    sentinel:
      url: https://sentinel.example/watchdogs/prod/heartbeat
      token: "change-me"
      interval_seconds: 60
```

## `app.observer`

Omit `app.observer` and the registry readings stay available. `log` and `logs` answer `LOGS_DISABLED`. `analyze`, `refine`, `list_reports`, `get_report`, and `delete_report` answer `ANALYSIS_DISABLED`. No SQLite file is opened, and `kontiki.peers.ai` is not read.

A null `observer`, `logs`, `auto`, or `scheduled` block prevents startup. A partial `logs` block prevents startup. A `scheduled` block without `cron` or `prompt` prevents startup, including when `enabled` is false. Omit `logs`, `analysis`, `auto`, or `scheduled` and that part stays off.

| Key | Default | Description |
|-----|---------|-------------|
| `app.observer.logs.directory` | *(required when `logs` is set)* | Directory of service log files. |
| `app.observer.logs.max_lines` | *(required when `logs` is set)* | Maximum lines returned. `truncated` is true when the tail was cut. |
| `app.observer.analysis.sqlite_path` | *(required when `analysis` is set)* | Journal file. Created at setup. |
| `app.observer.analysis.ai_profile` | *(required when `analysis` is set)* | Sent as `profile` on `ai.run.requested`. |
| `app.observer.analysis.run_timeout_seconds` | *(required when `analysis` is set)* | Age after which a pending run is failed with `EXPIRED`. |
| `app.observer.analysis.recover_interval_seconds` | *(required when `analysis` is set)* | Seconds between expire sweeps. The sweep also runs at startup. |
| `app.observer.analysis.auto.on_incident` | `false` | Start an incident reading on a new exception fingerprint, and on entry into `degraded` or `down`. |
| `app.observer.analysis.auto.scheduled.enabled` | `true` | When `scheduled` is set, run the system reading on `cron`. `false` keeps `cron` and `prompt` and starts no run. |
| `app.observer.analysis.auto.scheduled.cron` | *(required when `scheduled` is set)* | Crontab of the system reading. It does not run at startup. |
| `app.observer.analysis.auto.scheduled.prompt` | *(required when `scheduled` is set)* | File read as the system-reading mission. |

```yaml
app:
  observer:
    logs:
      directory: /logs
      max_lines: 200
    analysis:
      sqlite_path: /var/lib/kontiki-monitor/observer.sqlite
      ai_profile: ops
      run_timeout_seconds: 900
      recover_interval_seconds: 60
      auto:
        on_incident: false
        scheduled:
          enabled: true
          cron: "0 7 * * *"
          prompt: /etc/kontiki-monitor/prompts/reading.md
```

With `analysis`, set `kontiki.peers.ai` to the AI service. If that session cannot be opened, `analyze` and `refine` return the error and no run is stored. The same failure on a scheduled tick is recorded on the registry.

### Registry readings

`census`, `exceptions`, `flows`, `flow`, and `failed_queues` need no observer block.

`retained_from` is the oldest event timestamp, before any scope filter. `covered` is false when `retained_from` is missing or later than `since`. A null `since` starts at `retained_from`.

A scope is `system` (no name), `group`, or `service`. A group scope keeps the services of that group. A flow stays whole when one of its hops is in the scope. `flow` returns the hop tree and drops context bodies. An unknown flow id is an empty tree. `failed_queues` returns a count per queue, not the message body.

### Logs

The file of an instance is `{service}-{id}.log`. `id` is the instance id without dashes, first 12 characters. Numeric backups (`{stem}.log.N`, highest N first) are read with the current file.

`log` opens each instance that has a hop on that flow. A matching line contains `[flow=<id>]`. Following lines that do not start a new record stay with it. Lines are merged by timestamp. Only the last `max_lines` are returned.

`logs` opens the instances in scope. A record is kept when its timestamp is inside `[since, until)`. The same cap applies. There is no `retained_from` and no `covered`.

### Journal

`analyze` starts a manual reading for one scope and one window (`1h`, `6h`, `24h`, `7d`). The run stays `pending` until `ai.run.completed` or `ai.run.failed`. The journal stores the mission. The session receives a fixed preamble, a blank line, then that mission.

`refine` revises one `ready` report. The new run keeps the parent scope and period. The mission is the text sent to `refine`. An unknown id is `REPORT_NOT_FOUND`. A report that is not `ready` is `REPORT_NOT_READY`. Empty instructions are `EMPTY_INSTRUCTIONS`. A refused refine leaves the journal unchanged.

`list_reports` returns every run, newest first. `get_report` returns one run, including `synthesis` or the failure `code` and `message`. A reply that arrives after the run is `ready` leaves the row unchanged. An empty synthesis is stored as `failed`.

`delete_report` removes one finished run (`ready` or `failed`). The reply is `{}`. An unknown id is `REPORT_NOT_FOUND`. A `pending` run is `REPORT_NOT_READY` and stays in the journal. Deleting a parent leaves refine children in place; their `parent_id` is unchanged.

A scheduled run uses scope `system`. `since` is the previous scheduled run's `until`, or `retained_from` when none exists. `until` is the time of the tick. The mission is the prompt file. A pending scheduled run is left in place. With `enabled: false` the tick returns without opening a session. The recover task fails a pending run, manual, scheduled, or incident, once it is older than `run_timeout_seconds`. A `ready` run stays `ready`.

With `on_incident: true`, a reading starts after the alert is published. The alert payload is unchanged. The trigger is a new exception fingerprint (service, type, message), or an entry into `degraded` or `down`. A repeat of the same fingerprint, a recover, a return to `active`, a silenced service, and `kontiki-monitor` itself do not start a reading.

One service has one incident run in flight and one slot. Incidents that arrive during the run accumulate in that slot. When the run becomes `ready`, `failed`, or `expired`, one follow-up run starts with those facts and the slot is cleared.

The run origin is `incident`. The scope is `service`. The window is `1h`, ending when the run starts. The mission is the journal preamble, then a fixed text: the report adds what the alert does not say, keeps to findings that explain the incident, its context or its consequences, separates facts from hypotheses, and leaves out irrelevant metrics and repetition. The window bounds events, logs, and flows. Live readings stay open. The grouped facts follow on the same line. `list_reports`, `get_report`, `refine`, and `delete_report` apply as for any other run.

If the session cannot be opened, no incident run is stored and the slot is not filled again by that failure. A warning is logged. The error is not raised. A `failed` or `expired` incident run is not a new incident.

## Run

The broker and the registry come from `stack/common.services.yaml`. `config/default.yaml` is the service file. `config/embedded.yaml` adds the demo fleet.

```bash
docker run --rm \
  -v "$PWD/stack:/stack:ro" \
  -v "$PWD/config:/config:ro" \
  ghcr.io/kontiki-org/kontiki-monitor:4.1.0 \
  --config /stack/common.services.yaml \
  --config /config/default.yaml \
  --config /config/embedded.yaml
```

From a checkout:

```bash
poetry run kontiki-monitor \
  --config stack/common.services.yaml \
  --config config/default.yaml \
  --config config/embedded.yaml
```
