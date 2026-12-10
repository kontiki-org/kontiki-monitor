# Disk occupation for alerts. Integer percent from shutil.disk_usage.
import shutil

DISK_SPACE_HIGH = "disk_space_high"
DISK_PATH_UNAVAILABLE = "disk_path_unavailable"
SEVERITY_CRITICAL = "critical"
SEVERITY_WARNING = "warning"


def collect_disk_state(paths):
    mounts = {}
    for path in paths:
        try:
            mounts[path] = {"used_percent": _used_percent(path)}
        except OSError as exc:
            mounts[path] = {"error": _os_error_message(exc)}
    return mounts


def severity_for_usage(used_percent, warning_used_percent, critical_used_percent):
    if used_percent >= critical_used_percent:
        return SEVERITY_CRITICAL
    if used_percent >= warning_used_percent:
        return SEVERITY_WARNING
    return None


# -----
# Internal
# -----


def _used_percent(path):
    usage = shutil.disk_usage(path)
    if usage.total <= 0:
        return 0
    return int((usage.used * 100) / usage.total)


def _os_error_message(exc):
    if exc.strerror:
        return str(exc.strerror).strip()
    return str(exc).strip()
