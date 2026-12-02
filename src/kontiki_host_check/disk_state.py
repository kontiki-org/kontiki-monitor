"""Disk occupation and path-availability judgment from mount snapshots."""

import shutil

# ---------------------------------------------------------------------------
# Snapshots and the thresholds the delegate uses to open or recover an alert.
# ---------------------------------------------------------------------------

DISK_SPACE_HIGH = "disk_space_high"
DISK_PATH_UNAVAILABLE = "disk_path_unavailable"
SEVERITY_CRITICAL = "critical"

DISK_POLL_INTERVAL_CONFIG_KEY = "host_check.poll_interval_seconds"


def collect_disk_state(paths, hostname):
    mounts = {}
    for path in paths:
        try:
            mounts[path] = {"used_percent": _used_percent_for_path(path)}
        except OSError as exc:
            mounts[path] = {"error": _os_error_message(exc)}
    return {"hostname": hostname, "mounts": mounts}


def severity_for_usage(used_percent, warning_used_percent, critical_used_percent):
    if used_percent >= critical_used_percent:
        return SEVERITY_CRITICAL
    if used_percent >= warning_used_percent:
        return _SEVERITY_WARNING
    return None


def mount_error(mount):
    if not isinstance(mount, dict):
        return None
    error = mount.get("error")
    if error is None:
        return None
    text = str(error).strip()
    if not text:
        return None
    return text


def mount_used_percent(mount):
    if not isinstance(mount, dict):
        return 0
    if mount.get("used_percent") is None:
        return 0
    return int(mount.get("used_percent"))


# -----
# Internal
# -----

_SEVERITY_WARNING = "warning"


def _used_percent_for_path(path):
    usage = shutil.disk_usage(path)
    if usage.total <= 0:
        return 0
    return int((usage.used * 100) / usage.total)


def _os_error_message(exc):
    strerror = exc.strerror
    if strerror:
        return str(strerror).strip()
    return str(exc).strip()
