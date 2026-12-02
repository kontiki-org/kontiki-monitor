import logging
import socket
from datetime import datetime, timedelta, timezone

from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate

from kontiki_host_check.catalog import build_alert_subscription_catalog
from kontiki_host_check.disk_state import (
    DISK_PATH_UNAVAILABLE,
    DISK_SPACE_HIGH,
    SEVERITY_CRITICAL,
    collect_disk_state,
    mount_error,
    mount_used_percent,
    severity_for_usage,
)
from kontiki_host_check.names import HOST_CHECK_SERVICE_NAME


class HostCheckDelegate(ServiceDelegate):
    async def setup(self):
        settings = self.container.settings.host_check
        self._host = settings.host
        self._paths = list(settings.paths)
        self._warning_used_percent = settings.warning_used_percent
        self._critical_used_percent = settings.critical_used_percent
        self._category = settings.category
        self._ttl_hours = settings.alert_ttl_hours
        self._open_high = {}
        self._open_unavailable = {}
        logging.info(
            "HostCheckDelegate configured host=%s category=%s paths=%s "
            "warning_used_percent=%s critical_used_percent=%s",
            self._host,
            self._category,
            self._paths,
            self._warning_used_percent,
            self._critical_used_percent,
        )

    def get_alert_subscription_catalog(self):
        return build_alert_subscription_catalog(category=self._category)

    def list_open_alerts(self):
        alerts = [entry["alert"] for entry in self._open_high.values()]
        alerts.extend(entry["alert"] for entry in self._open_unavailable.values())
        return sorted(alerts, key=lambda alert: alert.alert_id)

    def build_disk_alerts_from_host(self):
        hostname = socket.gethostname()
        state = collect_disk_state(self._paths, hostname)
        return self._evaluate(state)

    def _evaluate(self, disk_state):
        if not isinstance(disk_state, dict):
            disk_state = {}
        hostname = str(disk_state.get("hostname") or "").strip()
        mounts = disk_state.get("mounts")
        if not isinstance(mounts, dict):
            mounts = {}

        current_high = {}
        current_unavailable = {}
        usage_by_path = {}

        for path in self._paths:
            mount = mounts.get(path)
            error = mount_error(mount)
            if error is not None:
                current_unavailable[path] = error
                usage_by_path[path] = 0
                continue
            used_percent = mount_used_percent(mount)
            usage_by_path[path] = used_percent
            severity = severity_for_usage(
                used_percent,
                self._warning_used_percent,
                self._critical_used_percent,
            )
            if severity is not None:
                current_high[path] = severity

        alerts = []

        for path in list(self._open_high):
            if path not in current_high:
                alerts.append(
                    self._build_high_alert(
                        path=path,
                        hostname=hostname,
                        used_percent=usage_by_path.get(path, 0),
                        severity="low",
                        resolution="recovered",
                    )
                )

        for path in list(self._open_unavailable):
            if path not in current_unavailable:
                alerts.append(
                    self._build_unavailable_alert(
                        path=path,
                        hostname=hostname,
                        error="",
                        severity="low",
                        resolution="recovered",
                    )
                )

        next_high = {}
        for path, severity in current_high.items():
            previous = self._open_high.get(path)
            if previous is not None and previous["severity"] == severity:
                next_high[path] = previous
                continue
            alert = self._build_high_alert(
                path=path,
                hostname=hostname,
                used_percent=usage_by_path[path],
                severity=severity,
                resolution="open",
            )
            alerts.append(alert)
            next_high[path] = {"severity": severity, "alert": alert}

        next_unavailable = {}
        for path, error in current_unavailable.items():
            previous = self._open_unavailable.get(path)
            if previous is not None:
                next_unavailable[path] = previous
                continue
            alert = self._build_unavailable_alert(
                path=path,
                hostname=hostname,
                error=error,
                severity=SEVERITY_CRITICAL,
                resolution="open",
            )
            alerts.append(alert)
            next_unavailable[path] = {"alert": alert}

        self._open_high = next_high
        self._open_unavailable = next_unavailable
        return alerts

    def _expires_at(self, occurred_at):
        if self._ttl_hours is not None and self._ttl_hours > 0:
            return occurred_at + timedelta(hours=self._ttl_hours)
        return None

    def _build_high_alert(self, path, hostname, used_percent, severity, resolution):
        alert_id = "disk:%s:%s" % (self._host, path)
        if resolution == "open":
            title = "%s on %s disk occupation high" % (path, self._host)
        else:
            title = "%s on %s disk occupation recovered" % (path, self._host)

        occurred_at = datetime.now(timezone.utc)
        return NormalizedAlert(
            alert_id=alert_id,
            source=HOST_CHECK_SERVICE_NAME,
            category=self._category,
            event_type=DISK_SPACE_HIGH,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "host": self._host,
                "hostname": hostname,
                "path": path,
                "used_percent": used_percent,
                "warning_used_percent": self._warning_used_percent,
                "critical_used_percent": self._critical_used_percent,
                "severity": severity,
                "resolution": resolution,
            },
            expires_at=self._expires_at(occurred_at),
        )

    def _build_unavailable_alert(self, path, hostname, error, severity, resolution):
        alert_id = "disk:%s:%s:unavailable" % (self._host, path)
        if resolution == "open":
            title = "%s on %s disk path unavailable" % (path, self._host)
        else:
            title = "%s on %s disk path recovered" % (path, self._host)

        occurred_at = datetime.now(timezone.utc)
        return NormalizedAlert(
            alert_id=alert_id,
            source=HOST_CHECK_SERVICE_NAME,
            category=self._category,
            event_type=DISK_PATH_UNAVAILABLE,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "host": self._host,
                "hostname": hostname,
                "path": path,
                "error": error,
                "severity": severity,
                "resolution": resolution,
            },
            expires_at=self._expires_at(occurred_at),
        )
