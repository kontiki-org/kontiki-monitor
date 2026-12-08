"""Local Behave helpers (no dependency on boomerang.testing)."""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml


def repo_root():
    path = Path(__file__).resolve().parent
    while path != path.parent:
        if (path / "pyproject.toml").is_file():
            return path
        path = path.parent
    raise FileNotFoundError("repo root (pyproject.toml) not found")


def write_temp_config(config):
    fd, config_path = tempfile.mkstemp(suffix=".yaml")
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        yaml.safe_dump(config, handle, sort_keys=False)
    return config_path


def start_kontiki_subprocess(service_entrypoint, config, amqp_disconnected=False):
    config_path = write_temp_config(config)
    root = repo_root()
    env = os.environ.copy()
    path_parts = [str(root / "src"), str(root)]
    existing = env.get("PYTHONPATH", "")
    if existing:
        path_parts.append(existing)
    env["PYTHONPATH"] = os.pathsep.join(path_parts)
    if amqp_disconnected:
        command = [
            sys.executable,
            "-m",
            "tests.support.run_service_amqp_disconnected",
            service_entrypoint,
            "--config",
            config_path,
        ]
    else:
        command = [
            sys.executable,
            "-m",
            "kontiki.runner.__main__",
            service_entrypoint,
            "--config",
            config_path,
        ]
    proc = subprocess.Popen(
        command,
        cwd=str(root),
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.PIPE,
    )
    return proc, config_path


def safe_unlink(path):
    if not path:
        return
    if not os.path.isfile(path):
        return
    try:
        os.unlink(path)
    except OSError:
        pass
