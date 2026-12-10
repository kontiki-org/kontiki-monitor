# Subprocess entry for kontiki-host, plus the control socket the steps use to
# call HostDelegate.record and DockerDelegate.sample on the live instance.
import asyncio
import json
import os
import signal
import socket
import subprocess
import sys
import time
from datetime import datetime

import yaml
from kontiki.container import ServiceContainer

import kontiki_host.delegates.docker as docker_delegate
import kontiki_host.delegates.host as host_delegate
from kontiki_host.service import KontikiHostService
from tests.support.harness import repo_root

CONTAINER_HOSTNAME = "box-a7f2"
_CLOCK = {"at": None}


class _Clock:
    def __init__(self, real):
        self._real = real

    def now(self, tz=None):
        frozen = _CLOCK["at"]
        if frozen is None:
            return self._real.now(tz)
        return frozen

    def fromisoformat(self, value):
        return self._real.fromisoformat(value)


def _install_harness_patches():
    host_delegate.datetime = _Clock(host_delegate.datetime)
    docker_delegate.datetime = _Clock(docker_delegate.datetime)
    socket.gethostname = lambda: CONTAINER_HOSTNAME


def write_host_config(directory, config):
    # Short drain so scenario teardown does not wait out the default grace.
    kontiki = config.setdefault("kontiki", {})
    shutdown = kontiki.setdefault("shutdown", {})
    shutdown.setdefault("grace_seconds", 1)
    path = os.path.join(directory, "kontiki-host.yaml")
    with open(path, "w", encoding="utf-8") as handle:
        yaml.safe_dump(config, handle, sort_keys=False)
    return path


def start_kontiki_host_process(config_path, control_path):
    root = repo_root()
    env = os.environ.copy()
    path_parts = [str(root / "src"), str(root)]
    existing = env.get("PYTHONPATH", "")
    if existing:
        path_parts.append(existing)
    env["PYTHONPATH"] = os.pathsep.join(path_parts)
    return subprocess.Popen(
        [
            sys.executable,
            "-m",
            "tests.support.kontiki_host_runner",
            config_path,
            control_path,
        ],
        cwd=str(root),
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )


def control_call(control_path, request):
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    sock.connect(control_path)
    try:
        sock.sendall(json.dumps(request).encode() + b"\n")
        data = b""
        while b"\n" not in data:
            chunk = sock.recv(65536)
            if not chunk:
                break
            data += chunk
    finally:
        sock.close()
    response = json.loads(data.decode() or "{}")
    if not response.get("ok"):
        raise RuntimeError(response.get("error") or "kontiki-host control call failed")


def wait_until_ready(proc, control_path):
    deadline = time.time() + 20
    while time.time() < deadline:
        if proc.poll() is not None:
            stderr = ""
            if proc.stderr is not None:
                stderr = proc.stderr.read().decode(errors="replace")
            raise RuntimeError("kontiki-host exited before it was ready.\n%s" % stderr)
        if os.path.exists(control_path):
            try:
                control_call(control_path, {"op": "ping"})
                return
            except (ConnectionRefusedError, FileNotFoundError, ConnectionResetError):
                pass
        time.sleep(0.1)
    raise RuntimeError("kontiki-host control socket did not become ready")


def stop_fake_docker(context):
    fake = context.fake_docker
    context.fake_docker = None
    if fake is not None:
        fake.stop()


# -----
# Subprocess
# -----


def _dispatch(container, request):
    op = request["op"]
    if op == "ping":
        return
    if op == "clock":
        at = request.get("at")
        _CLOCK["at"] = None if at is None else datetime.fromisoformat(at)
        return
    service = container.service_instance
    if op == "record":
        raw = request["reading"]
        service.machine.record(raw, datetime.fromisoformat(raw["at"]))
        return
    if op == "sample_docker":
        previous = _CLOCK["at"]
        at = request.get("at")
        if at is not None:
            _CLOCK["at"] = datetime.fromisoformat(at)
        try:
            service.docker.sample()
        finally:
            if at is not None:
                _CLOCK["at"] = previous
        return
    raise RuntimeError("Unknown control op %s" % op)


async def _handle(reader, writer, container):
    line = await reader.readline()
    try:
        _dispatch(container, json.loads(line.decode()))
        response = {"ok": True}
    except Exception as exc:
        response = {"ok": False, "error": "%s: %s" % (type(exc).__name__, exc)}
    writer.write(json.dumps(response).encode() + b"\n")
    await writer.drain()
    writer.close()


async def _serve(config_path, control_path):
    _install_harness_patches()
    container = ServiceContainer(KontikiHostService, "0", [config_path], False)
    await container.setup()
    await container.start()
    if os.path.exists(control_path):
        os.unlink(control_path)
    stop_event = asyncio.Event()
    loop = asyncio.get_running_loop()
    loop.add_signal_handler(signal.SIGTERM, stop_event.set)
    loop.add_signal_handler(signal.SIGINT, stop_event.set)

    async def handle(reader, writer):
        await _handle(reader, writer, container)

    server = await asyncio.start_unix_server(handle, path=control_path)
    await stop_event.wait()
    server.close()
    await server.wait_closed()
    await container.stop()


def main():
    asyncio.run(_serve(sys.argv[1], sys.argv[2]))


if __name__ == "__main__":
    main()
