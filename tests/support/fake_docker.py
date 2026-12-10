# Unix socket that speaks the Docker Engine calls kontiki-host makes.
import json
import os
import socket
import threading
from datetime import datetime
from urllib.parse import urlsplit


class FakeDocker:
    def __init__(self, path):
        self.path = path
        self._lock = threading.Lock()
        self._containers = []
        self._stats = {}
        self._events = []
        self._stop = threading.Event()
        parent = os.path.dirname(path)
        if parent:
            os.makedirs(parent, exist_ok=True)
        if os.path.exists(path):
            os.unlink(path)
        self._sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._sock.bind(path)
        self._sock.listen(16)
        self._sock.settimeout(0.2)
        self._thread = threading.Thread(target=self._serve, daemon=True)
        self._thread.start()

    def set_containers(self, containers):
        with self._lock:
            self._containers = list(containers)
            self._stats = {}

    def set_stats(self, container_id, cpu_percent, memory_bytes):
        with self._lock:
            self._stats[container_id] = (cpu_percent, memory_bytes)

    def set_events(self, events):
        with self._lock:
            self._events = list(events)

    def stop(self):
        self._stop.set()
        try:
            self._sock.close()
        except OSError:
            pass
        self._thread.join(timeout=2)
        if os.path.exists(self.path):
            try:
                os.unlink(self.path)
            except OSError:
                pass

    # -----
    # Internal
    # -----

    def _serve(self):
        while not self._stop.is_set():
            try:
                conn, _addr = self._sock.accept()
            except (TimeoutError, OSError):
                continue
            try:
                self._handle(conn)
            finally:
                conn.close()

    def _handle(self, conn):
        data = b""
        while b"\r\n\r\n" not in data:
            chunk = conn.recv(65536)
            if not chunk:
                return
            data += chunk
        line = data.split(b"\r\n", 1)[0].decode()
        target = line.split(" ")[1]
        parsed = urlsplit(target)
        status, body = self._route(parsed.path)
        if isinstance(body, str):
            payload = body.encode()
        else:
            payload = json.dumps(body).encode()
        reason = "OK" if status == 200 else "Error"
        header = (
            "HTTP/1.1 %s %s\r\n"
            "Content-Type: application/json\r\n"
            "Content-Length: %s\r\n"
            "Connection: close\r\n"
            "\r\n" % (status, reason, len(payload))
        )
        conn.sendall(header.encode() + payload)

    def _route(self, path):
        if path == "/v1.43/version":
            return 200, {"ApiVersion": "1.43"}
        if path == "/v1.43/containers/json":
            with self._lock:
                return 200, [{"Id": item["id"]} for item in self._containers]
        if path == "/v1.43/events":
            return 200, self._events_body()
        parts = path.split("/")
        # /v1.43/containers/{id}/json|stats
        if len(parts) == 5 and parts[1] == "v1.43" and parts[2] == "containers":
            container_id = parts[3]
            kind = parts[4]
            if kind == "json":
                info = self._inspect(container_id)
                if info is None:
                    return 404, {"message": "No such container"}
                return 200, info
            if kind == "stats":
                return 200, self._stats_body(container_id)
        return 200, {}

    def _inspect(self, container_id):
        with self._lock:
            for item in self._containers:
                if item["id"] == container_id:
                    return _inspect(item)
        return None

    def _stats_body(self, container_id):
        with self._lock:
            cpu_percent, memory_bytes = self._stats.get(container_id, (None, 0))
        return _stats(cpu_percent, memory_bytes)

    def _events_body(self):
        with self._lock:
            events = list(self._events)
        lines = [_engine_event(event) for event in events]
        return "\n".join(json.dumps(line) for line in lines)


def _inspect(item):
    state = {
        "Status": item["state"],
        "ExitCode": item.get("exit_code") or 0,
        "OOMKilled": bool(item.get("oom")),
    }
    if item.get("health"):
        state["Health"] = {"Status": item["health"]}
    cpu_limit = item.get("cpu_limit") or 0
    memory_limit = item.get("memory_limit") or 0
    config = {
        "Image": item.get("image") or "",
        "Entrypoint": item.get("entrypoint"),
        "Cmd": item.get("cmd"),
    }
    healthcheck = item.get("healthcheck")
    if healthcheck is not None:
        config["Healthcheck"] = {
            "Test": healthcheck.get("test") or [],
            "Interval": _seconds_to_ns(healthcheck.get("interval_seconds")),
            "Timeout": _seconds_to_ns(healthcheck.get("timeout_seconds")),
            "Retries": healthcheck.get("retries") or 0,
            "StartPeriod": _seconds_to_ns(healthcheck.get("start_period_seconds")),
        }
    restart = item.get("restart_policy") or {"name": "no", "maximum_retry_count": 0}
    mounts = []
    for mount in item.get("mounts") or []:
        mounts.append(
            {
                "Type": mount.get("type") or "",
                "Source": mount.get("source") or "",
                "Destination": mount.get("destination") or "",
                "RW": not bool(mount.get("read_only")),
            }
        )
    return {
        "Id": item["id"],
        "Name": "/" + item["name"],
        "Image": item.get("image_id") or "",
        "Config": config,
        "State": state,
        "HostConfig": {
            "NanoCpus": int(cpu_limit * 1_000_000_000) if cpu_limit else 0,
            "Memory": memory_limit or 0,
            "NetworkMode": item.get("network_mode") or "",
            "PidMode": item.get("pid_mode") or "",
            "Init": bool(item.get("init")),
            "RestartPolicy": {
                "Name": restart.get("name") or "no",
                "MaximumRetryCount": restart.get("maximum_retry_count") or 0,
            },
        },
        "Mounts": mounts,
    }


def _seconds_to_ns(value):
    if not value:
        return 0
    return int(value * 1_000_000_000)


def _stats(cpu_percent, memory_bytes):
    # percent = (cpu_delta / system_delta) * online_cpus * 100, online_cpus = 1.
    if cpu_percent is None:
        cpu_delta = 0
        system_delta = 0
    else:
        cpu_delta = cpu_percent
        system_delta = 100
    return {
        "cpu_stats": {
            "online_cpus": 1,
            "cpu_usage": {"total_usage": cpu_delta},
            "system_cpu_usage": system_delta,
        },
        "precpu_stats": {
            "cpu_usage": {"total_usage": 0},
            "system_cpu_usage": 0,
        },
        "memory_stats": {"usage": memory_bytes or 0},
    }


def _engine_event(event):
    moment = datetime.fromisoformat(event["at"])
    action = event["type"]
    if action == "health_status":
        action = "health_status: %s" % event["health"]
    attributes = {
        "name": event.get("name") or "",
        "image": event.get("image") or "",
        "imageID": event.get("image_id") or "",
    }
    if event.get("exit_code") is not None:
        attributes["exitCode"] = str(event["exit_code"])
    if event.get("oom") is True:
        attributes["oomKilled"] = "true"
    return {
        "Type": "container",
        "Action": action,
        "Actor": {"ID": event["id"], "Attributes": attributes},
        "timeNano": int(moment.timestamp()) * 1_000_000_000,
    }
