# Docker Engine reads over a Unix socket. GET only.
import http.client
import json
import socket
from datetime import datetime, timezone
from urllib.parse import urlencode

from kontiki_host.models import DockerUnavailable, number, stamp

_API = "/v1.43"
_KEPT = {"create", "start", "die", "restart", "oom", "destroy", "health_status"}


class DockerClient:
    def __init__(self, socket_url):
        self._path = _socket_path(socket_url)

    def ping(self):
        self._json("/version")

    def inventory(self):
        listed = self._json("/containers/json", {"all": "1"})
        rows = []
        for item in listed:
            info = self._json_if_present("/containers/%s/json" % item["Id"])
            if info is None:
                continue
            rows.append(_inventory(info))
        rows.sort(key=lambda row: row["id"])
        return rows

    def sample_rows(self):
        rows = []
        for item in self.inventory():
            if item["state"] != "running":
                continue
            stats = self._json_if_present(
                "/containers/%s/stats" % item["id"], {"stream": "false"}
            )
            if stats is None:
                continue
            percent = _cpu_percent(stats)
            if percent is None:
                continue
            row = dict(item)
            row["cpu_percent"] = number(percent)
            row["memory_bytes"] = number(_memory_bytes(stats))
            rows.append(row)
        return rows

    def inspect(self, container_id):
        info = self._json_if_present("/containers/%s/json" % container_id)
        if info is None:
            return None
        return _deployment(info)

    def events(self, since, until):
        status, body = self._raw(
            "/events",
            {
                "since": str(since),
                "until": str(until),
                "filters": json.dumps({"type": ["container"]}),
            },
        )
        if status >= 400:
            raise RuntimeError("Docker GET /events returned %s" % status)
        found = []
        for line in body.decode().splitlines():
            line = line.strip()
            if not line:
                continue
            event = _event(json.loads(line))
            if event is not None:
                found.append(event)
        return found

    # -----
    # Internal
    # -----

    def _json(self, path, query=None):
        status, body = self._raw(path, query)
        if status >= 400:
            raise RuntimeError("Docker GET %s returned %s" % (path, status))
        if not body:
            return []
        return json.loads(body)

    def _json_if_present(self, path, query=None):
        # Container gone between list and inspect/stats.
        status, body = self._raw(path, query)
        if status == 404:
            return None
        if status >= 400:
            raise RuntimeError("Docker GET %s returned %s" % (path, status))
        if not body:
            return []
        return json.loads(body)

    def _raw(self, path, query=None):
        target = _API + path
        if query:
            target += "?" + urlencode(query)
        conn = _UnixHTTPConnection(self._path)
        try:
            conn.request("GET", target)
            response = conn.getresponse()
            body = response.read()
            return response.status, body
        except OSError as exc:
            raise DockerUnavailable("Docker is unreachable.") from exc
        finally:
            conn.close()


class _UnixHTTPConnection(http.client.HTTPConnection):
    def __init__(self, path):
        super().__init__("localhost")
        self._unix = path

    def connect(self):
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.connect(self._unix)
        self.sock = sock


def _socket_path(socket_url):
    if socket_url.startswith("unix://"):
        return socket_url[len("unix://") :]
    return socket_url


def _inventory(info):
    state = info["State"]
    host = info["HostConfig"]
    status = state["Status"]
    health = None
    if state.get("Health"):
        health = state["Health"].get("Status")
    nano = host.get("NanoCpus") or 0
    memory = host.get("Memory") or 0
    exit_code = None
    if status != "running":
        exit_code = state.get("ExitCode")
    return {
        "id": info["Id"][:12],
        "name": info["Name"].lstrip("/"),
        "state": status,
        "health": health,
        "image": info["Config"]["Image"],
        "image_id": info.get("Image"),
        "cpu_limit": number(nano / 1_000_000_000) if nano else None,
        "memory_limit": memory or None,
        "exit_code": exit_code,
        "oom": bool(state.get("OOMKilled")),
    }


def _deployment(info):
    config = info["Config"]
    host = info["HostConfig"]
    nano = host.get("NanoCpus") or 0
    memory = host.get("Memory") or 0
    restart = host.get("RestartPolicy") or {}
    return {
        "id": info["Id"][:12],
        "name": info["Name"].lstrip("/"),
        "image": config.get("Image") or "",
        "image_id": info.get("Image"),
        "entrypoint": _executable(config.get("Entrypoint")),
        "cmd": _executable(config.get("Cmd")),
        "healthcheck": _healthcheck(config.get("Healthcheck")),
        "mounts": _mounts(info.get("Mounts")),
        "network_mode": host.get("NetworkMode") or "",
        "pid_mode": host.get("PidMode") or "",
        "init": bool(host.get("Init")),
        "cpu_limit": number(nano / 1_000_000_000) if nano else None,
        "memory_limit": memory or None,
        "restart_policy": {
            "name": restart.get("Name") or "no",
            "maximum_retry_count": int(restart.get("MaximumRetryCount") or 0),
        },
    }


def _executable(value):
    if not value:
        return None
    return [value[0]]


def _healthcheck(raw):
    if not raw:
        return None
    return {
        "test": list(raw.get("Test") or []),
        "interval_seconds": _ns_to_seconds(raw.get("Interval")),
        "timeout_seconds": _ns_to_seconds(raw.get("Timeout")),
        "retries": int(raw.get("Retries") or 0),
        "start_period_seconds": _ns_to_seconds(raw.get("StartPeriod")),
    }


def _ns_to_seconds(value):
    if not value:
        return 0
    return number(value / 1_000_000_000)


def _mounts(raw):
    rows = []
    for item in raw or []:
        rows.append(
            {
                "type": item.get("Type") or "",
                "source": item.get("Source") or "",
                "destination": item.get("Destination") or "",
                "read_only": not bool(item.get("RW", True)),
            }
        )
    return rows


def _cpu_percent(stats):
    # Empty precpu_stats (no system_cpu_usage) is a one-shot / first sample.
    cpu_stats = stats.get("cpu_stats") or {}
    precpu = stats.get("precpu_stats") or {}
    usage = cpu_stats.get("cpu_usage") or {}
    previous_usage = precpu.get("cpu_usage") or {}
    if "total_usage" not in usage or "total_usage" not in previous_usage:
        return None
    if "system_cpu_usage" not in cpu_stats or "system_cpu_usage" not in precpu:
        return None
    cpu = usage["total_usage"]
    previous = previous_usage["total_usage"]
    system = cpu_stats["system_cpu_usage"]
    previous_system = precpu["system_cpu_usage"]
    online = cpu_stats.get("online_cpus")
    if not online:
        per_cpu = usage.get("percpu_usage") or []
        online = len(per_cpu) or 1
    cpu_delta = cpu - previous
    system_delta = system - previous_system
    if system_delta <= 0 or cpu_delta < 0:
        return None
    return (cpu_delta / system_delta) * online * 100


def _memory_bytes(stats):
    usage = stats["memory_stats"]["usage"]
    details = stats["memory_stats"].get("stats") or {}
    cache = details.get("cache")
    if cache is None:
        cache = details.get("total_inactive_file")
    if cache is None:
        return usage
    return usage - cache


def _event(raw):
    if raw.get("Type") != "container":
        return None
    action = raw.get("Action") or ""
    health = None
    if action.startswith("health_status"):
        kind = "health_status"
        if ":" in action:
            health = action.split(":", 1)[1].strip()
    else:
        kind = action
    if kind not in _KEPT:
        return None
    actor = raw["Actor"]
    attributes = actor.get("Attributes") or {}
    if "timeNano" in raw:
        moment = datetime.fromtimestamp(raw["timeNano"] / 1e9, timezone.utc)
    else:
        moment = datetime.fromtimestamp(raw["time"], timezone.utc)
    event = {
        "at": stamp(moment),
        "type": kind,
        "id": actor["ID"][:12],
        "name": attributes.get("name") or "",
        "image": attributes.get("image") or "",
        "image_id": attributes.get("imageID") or attributes.get("image_id") or "",
    }
    if "exitCode" in attributes:
        event["exit_code"] = int(attributes["exitCode"])
    if kind == "oom":
        event["oom"] = True
    elif "oomKilled" in attributes:
        event["oom"] = str(attributes["oomKilled"]).lower() == "true"
    if health:
        event["health"] = health
    return event
