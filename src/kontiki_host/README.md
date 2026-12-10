# kontiki-host

`kontiki-host` publishes disk `alert.normalized` events and exposes host and Docker readings over RPC. Run one instance per machine. The full contract is in [docs/kontiki-host.md](../../docs/kontiki-host.md).

Distributed as its own PyPI package and GHCR image (not bundled with `kontiki-monitor`):

```bash
pip install kontiki-host
```

Image: `ghcr.io/kontiki-org/kontiki-host:1.0.0`.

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
| `app.host.filesystems` | `/` | Paths whose occupation is historized. Required non-empty when `disk` is set. |
| `app.host.disk` | unset | Disk alerts on `filesystems`. Omit to leave disk alerts off. |
| `app.host.disk.poll_interval_seconds` | *(required)* | Seconds between disk polls. |
| `app.host.disk.warning_used_percent` | `90` | Warning threshold (`1..100`). |
| `app.host.disk.critical_used_percent` | `95` | Critical threshold; at least `warning_used_percent`. |
| `app.host.disk.category` | `kontiki.host` | Alert category. |
| `app.host.disk.alert_ttl_hours` | unset | TTL on `expires_at`. Omit or null leaves alerts without expiry. |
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
    filesystems:
      - /
    disk:
      poll_interval_seconds: 30
  docker:
    socket: unix:///var/run/docker.sock
```

On a shared broker, set `kontiki.service_name` per host. That name is the Boomerang `source` and the subscription criterion `host`.

When `publish` raises `AmqpDisconnectedError`, that `alert.normalized` attempt is skipped.

## Run

```bash
docker run --rm \
  -v /proc:/host/proc:ro \
  -v /:/host/root:ro \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v "$PWD/stack:/stack:ro" \
  -v "$PWD/config:/config:ro" \
  ghcr.io/kontiki-org/kontiki-host:1.0.0 \
  --config /stack/common.services.yaml \
  --config /config/kontiki-host.yaml
```

Adjust mounts and `app.host.proc_path` / `net_path` / `filesystems` as in [docs/kontiki-host.md](../../docs/kontiki-host.md). From a checkout:

```bash
poetry run kontiki-host \
  --config stack/common.services.yaml \
  --config config/kontiki-host.yaml
```
