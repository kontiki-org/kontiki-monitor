# kontiki-host

`kontiki-host` publishes disk `alert.normalized` events and exposes host, Docker, and filesystem-inspection readings over RPC. Run one instance per machine.

Distributed as its own PyPI package and GHCR image (not bundled with `kontiki-monitor`):

```bash
pip install kontiki-host
```

Image: `ghcr.io/kontiki-org/kontiki-host:1.1.0`.

Framework options (`kontiki.*`) are documented with Kontiki. Restart the service after a YAML change. An unknown key under `app` prevents startup.

## `app`

| Key | Default | Description |
|-----|---------|-------------|
| `app.sqlite_path` | *(required)* | Shared SQLite history for host and Docker samples. |
| `app.retention_hours` | `168` | Hours kept in the store. |
| `app.sample_interval_seconds` | `60` | Host and Docker sample period. |
| `app.host` | unset | Machine readings. Omit to leave host RPCs `HOST_DISABLED`. |
| `app.host.proc_path` | `/proc` | Procfs for CPU, memory, diskstats, boot id, process counts. |
| `app.host.net_path` | `/proc/net` | Network counters (`dev`, `snmp`). |
| `app.host.monitored_filesystems` | `/` | Paths whose occupation is historized. Required non-empty when `alerting.disk` is set. |
| `app.host.alerting.disk` | unset | Disk alerts on `monitored_filesystems`. Omit to leave disk alerts off. |
| `app.host.alerting.disk.poll_interval_seconds` | *(required)* | Seconds between disk polls. |
| `app.host.alerting.disk.warning_used_percent` | `90` | Warning threshold (`1..100`). |
| `app.host.alerting.disk.critical_used_percent` | `95` | Critical threshold; at least `warning_used_percent`. |
| `app.host.alerting.disk.category` | `kontiki.host` | Alert category. |
| `app.host.alerting.disk.alert_ttl_hours` | unset | TTL on `expires_at`. Omit or null leaves alerts without expiry. |
| `app.host.inspection` | unset | On-demand filesystem inspection. Omit to leave inspection RPCs `*_DISABLED`. |
| `app.host.inspection.disk_usage_paths` | `[]` | Allowlist for `disk_top` and `list_path` (`scope=disk_usage`). |
| `app.host.inspection.browse_paths` | `[]` | Allowlist for `read_file`, `search`, and `list_path` (`scope=browse`). |
| `app.host.inspection.list_path_max_entries` | `100` | Max entries returned by `list_path`. |
| `app.docker` | unset | Docker inventory and events. Omit to leave Docker RPCs `DOCKER_DISABLED`. |
| `app.docker.socket` | *(required when present)* | Docker Engine Unix socket, e.g. `unix:///var/run/docker.sock`. |

```yaml
kontiki:
  service_name: edge-1
app:
  sqlite_path: /data/host.sqlite
  retention_hours: 168
  sample_interval_seconds: 60
  host:
    monitored_filesystems:
      - /
    alerting:
      disk:
        poll_interval_seconds: 30
    inspection:
      disk_usage_paths:
        - /var/lib/docker
        - /var/log
      browse_paths:
        - /opt/kontiki
      list_path_max_entries: 100
  docker:
    socket: unix:///var/run/docker.sock
```

On a shared broker, set `kontiki.service_name` per host. That name is the Boomerang `source` and the subscription criterion `host`.

## Alerts

`disk_space_high` opens at `warning`, then at `critical` when occupation crosses the second threshold. The same severity is not republished. Below the warning threshold the same `alert_id` recovers. `disk_path_unavailable` opens when a path cannot be read, and recovers when it can. `alert_id` is `disk:{service_name}:{path}` and `disk:{service_name}:{path}:unavailable`. `list_open_alerts` returns the open disk alerts, sorted by `alert_id`. The open set is in memory.

## Readings

`since` and `until` are optional UTC timestamps with an offset. The window is `[since, until)`. A null `since` starts at `retained_from`. A null `until` is the time of the call. `series` and `container_series` refuse a window of more than 300 steps (`WINDOW_TOO_WIDE`).

| RPC | Role |
|-----|------|
| `summary` | Current machine and aggregates for the window. |
| `series` | Stored points of one host metric. |
| `zombie_processes` | Zombies grouped by parent. |
| `process` | One process by pid. |
| `list_path` | Immediate entries of an allowlisted directory. `scope` is `disk_usage` or `browse`. |
| `disk_top` | Heaviest immediate children under a `disk_usage` path. |
| `read_file` | Line range of an allowlisted text file. |
| `search` | Name and content matches under a `browse` path. |
| `containers` | Current container inventory. |
| `container_summary` | CPU and memory aggregates for the window. |
| `container_series` | Stored points of `cpu_percent` or `mem_bytes`. |
| `container_events` | Docker events in the window, newest 300 at most. |
| `container_inspect` | Deployment fields of one container. |

Host metrics: `cpu_percent`, `load1`, `cpu_iowait_percent`, `mem_available_bytes`, `swap_used_bytes`, `process_count`, `zombie_count`, `swap_in_pages`, `swap_out_pages`, `fs_used_percent`, `disk_read_bytes`, `disk_write_bytes`, `net_rx_errors`, `net_tx_errors`, `net_rx_drops`, `net_tx_drops`, `tcp_retransmissions`, `tcp_resets`. `fs_used_percent`, the disk counters, and the interface counters take a `subject`.

When `publish` raises `AmqpDisconnectedError`, that `alert.normalized` attempt is skipped.

## Run

```bash
docker run --rm \
  -v /proc:/host/proc:ro \
  -v /:/host/root:ro \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$PWD/stack:/stack:ro" \
  -v "$PWD/config:/config:ro" \
  ghcr.io/kontiki-org/kontiki-host:1.1.0 \
  --config /stack/common.services.yaml \
  --config /config/kontiki-host.yaml
```

In a container, set `app.host.proc_path`, `net_path`, and `monitored_filesystems` to the mount points. From a checkout:

```bash
poetry run kontiki-host \
  --config stack/common.services.yaml \
  --config config/kontiki-host.yaml
```
