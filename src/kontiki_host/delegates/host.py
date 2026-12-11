# Host readings and disk alerts for one machine.
import logging
import socket
from datetime import datetime, timedelta, timezone

from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate

from kontiki_host.catalog import (
    build_alert_subscription_catalog,
    empty_alert_subscription_catalog,
)
from kontiki_host.collect.disk import (
    DISK_PATH_UNAVAILABLE,
    DISK_SPACE_HIGH,
    SEVERITY_CRITICAL,
    collect_disk_state,
    severity_for_usage,
)
from kontiki_host.collect.net import read_net
from kontiki_host.collect import inspect as fs_inspect
from kontiki_host.collect.proc import (
    read_filesystems,
    read_proc,
    read_process,
    read_zombie_groups,
)
from kontiki_host.config import DEFAULT_LIST_PATH_MAX_ENTRIES, ensure_sample_interval
from kontiki_host.models import (
    HostDisabled,
    ProcessNotFound,
    SubjectRequired,
    UnknownMetric,
    counter_aggregate,
    gauge_aggregate,
    number,
    resolve_window,
    stamp,
)
from kontiki_host.store import Store

_GAUGES = (
    "cpu_percent",
    "load1",
    "cpu_iowait_percent",
    "mem_available_bytes",
    "swap_used_bytes",
    "process_count",
    "zombie_count",
)
_COUNTERS = (
    "swap_in_pages",
    "swap_out_pages",
    "tcp_retransmissions",
    "tcp_resets",
)
_DISK = ("disk_read_bytes", "disk_write_bytes")
_NET = ("net_rx_errors", "net_tx_errors", "net_rx_drops", "net_tx_drops")
_SUBJECTS = frozenset(("fs_used_percent",) + _DISK + _NET)
_SERIES = frozenset(_GAUGES + _COUNTERS + tuple(_SUBJECTS))
_CPU = ("cpu_total", "cpu_idle", "cpu_iowait")


class HostDelegate(ServiceDelegate):
    async def setup(self):
        ensure_sample_interval(self.container.config)
        self._name = self.container.service_name
        self._app = self.container.settings.app
        self._host = self._app.host
        self._store = None
        self._counters = {}
        self._cpu = None
        self._boot_id = None
        self._open_high = {}
        self._open_unavailable = {}
        if self._host is None:
            logging.info("Host metrics source: off")
            return
        self._store = Store(self._app.sqlite_path)
        logging.info("Host metrics source: %s", self._host.proc_path)
        logging.info("Network metrics source: %s", self._host.net_path)
        logging.info(
            "Filesystem monitoring: %s",
            ", ".join(self._host.monitored_filesystems),
        )
        if self._disk_alerts() is None:
            logging.info("Disk alerts: off")
        else:
            logging.info("Disk alerts: on")
        inspection = self._host.inspection
        if inspection is None:
            logging.info("Filesystem inspection: off")
        else:
            logging.info(
                "Filesystem inspection disk_usage: %s",
                ", ".join(inspection.disk_usage_paths) or "off",
            )
            logging.info(
                "Filesystem inspection browse: %s",
                ", ".join(inspection.browse_paths) or "off",
            )
        logging.info("History store: %s", self._app.sqlite_path)

    async def stop(self):
        if self._store is not None:
            self._store.close()

    def catalog(self):
        disk = self._disk_alerts()
        if disk is None:
            return empty_alert_subscription_catalog(self._name)
        return build_alert_subscription_catalog(self._name, disk.category)

    def list_open_alerts(self):
        if self._disk_alerts() is None:
            return []
        alerts = [entry["alert"] for entry in self._open_high.values()]
        alerts.extend(entry["alert"] for entry in self._open_unavailable.values())
        return sorted(alerts, key=lambda alert: alert.alert_id)

    def sample(self):
        raw = read_proc(self._host.proc_path)
        raw.update(read_net(self._host.net_path))
        raw["filesystems"] = read_filesystems(self._host.monitored_filesystems)
        raw["hostname"] = socket.gethostname()
        self.record(raw, datetime.now(timezone.utc))

    def record(self, raw, at):
        at_text = stamp(at)
        points = []
        if "load1" in raw:
            points.append(("load1", "", raw["load1"]))
        if "process_count" in raw:
            points.append(("process_count", "", raw["process_count"]))
        if "zombie_count" in raw:
            points.append(("zombie_count", "", raw["zombie_count"]))
        if "memory_available_bytes" in raw:
            points.append(("mem_available_bytes", "", raw["memory_available_bytes"]))
        if "swap_total_bytes" in raw and "swap_free_bytes" in raw:
            used = raw["swap_total_bytes"] - raw["swap_free_bytes"]
            points.append(("swap_used_bytes", "", used))
        self._cpu_points(raw, points)
        for metric in (
            "swap_in_pages",
            "swap_out_pages",
            "tcp_retransmissions",
            "tcp_resets",
        ):
            if metric in raw:
                delta = self._delta(metric, "", raw[metric])
                if delta is not None:
                    points.append((metric, "", delta))
        for item in raw.get("filesystems", []):
            points.append(("fs_used_percent", item["path"], item["used_percent"]))
        for item in raw.get("devices", []):
            name = item["name"]
            if name.startswith("loop") or name.startswith("ram"):
                continue
            for metric, key in (
                ("disk_read_bytes", "read_bytes"),
                ("disk_write_bytes", "write_bytes"),
            ):
                delta = self._delta(metric, name, item[key])
                if delta is not None:
                    points.append((metric, name, delta))
        for item in raw.get("interfaces", []):
            if item["name"] == "lo":
                continue
            for metric, key in (
                ("net_rx_errors", "rx_errors"),
                ("net_tx_errors", "tx_errors"),
                ("net_rx_drops", "rx_drops"),
                ("net_tx_drops", "tx_drops"),
            ):
                delta = self._delta(metric, item["name"], item[key])
                if delta is not None:
                    points.append((metric, item["name"], delta))
        boot = raw.get("boot_id")
        if boot and self._boot_id and boot != self._boot_id:
            self._store.add_restart(at_text, boot)
        if boot:
            self._boot_id = boot
        self._store.add_host_points(at_text, points)
        self._store.add_host_sample(
            at_text,
            raw.get("hostname") or socket.gethostname(),
            boot,
            _stored_number(raw.get("uptime_seconds")),
            raw.get("cpu_count"),
            raw.get("memory_total_bytes"),
            raw.get("swap_total_bytes"),
        )
        moment = datetime.fromisoformat(at_text)
        cutoff = stamp(moment - timedelta(hours=self._app.retention_hours))
        self._store.purge(cutoff)
        logging.info("host sample at=%s points=%s", at_text, len(points))

    def summary(self, since, until):
        self._require()
        window = self._window(since, until, cap=False)
        period = {
            "retained_from": window["retained_from"],
            "since": window["since"],
            "until": window["until"],
            "covered": window["covered"],
            "restarts": self._restarts(window),
        }
        for metric in _GAUGES:
            body = gauge_aggregate(self._points(metric, "", window), window["expected"])
            if body["count"]:
                period[metric] = body
        for metric in _COUNTERS:
            body = counter_aggregate(
                self._points(metric, "", window), window["expected"]
            )
            if body is not None:
                period[metric] = body
        filesystems = self._filesystems(window)
        if filesystems:
            period["filesystems"] = filesystems
        devices = self._groups(_DISK, window)
        if devices:
            period["devices"] = devices
        interfaces = self._groups(_NET, window)
        if interfaces:
            period["interfaces"] = interfaces
        return {"current": self._current(), "period": period}

    def series(self, metric, subject, since, until):
        self._require()
        if metric not in _SERIES:
            raise UnknownMetric("Unknown metric.")
        if metric in _SUBJECTS and not subject:
            raise SubjectRequired("This metric requires a subject.")
        window = self._window(since, until, cap=True)
        points = self._points(metric, subject or "", window)
        return {
            "retained_from": window["retained_from"],
            "since": window["since"],
            "until": window["until"],
            "covered": window["covered"],
            "count": len(points),
            "expected": window["expected"],
            "points": [{"at": at, "value": value} for at, value in points],
        }

    def build_disk_alerts(self):
        hostname = socket.gethostname()
        mounts = collect_disk_state(self._host.monitored_filesystems)
        return self._evaluate(hostname, mounts)

    def zombie_processes(self):
        self._require()
        return read_zombie_groups(self._host.proc_path)

    def process(self, pid):
        self._require()
        try:
            return read_process(self._host.proc_path, pid)
        except FileNotFoundError:
            raise ProcessNotFound("Process not found.")

    def list_path(self, path, scope):
        return fs_inspect.list_path(
            path,
            scope,
            self._disk_usage_paths(),
            self._browse_paths(),
            self._list_path_max_entries(),
        )

    def disk_top(self, path):
        return fs_inspect.disk_top(path, self._disk_usage_paths())

    def read_file(self, path, start_line, end_line):
        return fs_inspect.read_file(
            path, self._browse_paths(), start_line, end_line
        )

    def search(self, path, pattern):
        return fs_inspect.search(path, self._browse_paths(), pattern)

    # -----
    # Internal
    # -----

    def _require(self):
        if self._host is None:
            raise HostDisabled("Host readings are disabled.")

    def _disk_alerts(self):
        if self._host is None or self._host.alerting is None:
            return None
        return self._host.alerting.disk

    def _inspection(self):
        if self._host is None:
            return None
        return self._host.inspection

    def _disk_usage_paths(self):
        inspection = self._inspection()
        if inspection is None:
            return []
        return inspection.disk_usage_paths

    def _browse_paths(self):
        inspection = self._inspection()
        if inspection is None:
            return []
        return inspection.browse_paths

    def _list_path_max_entries(self):
        inspection = self._inspection()
        if inspection is None:
            return DEFAULT_LIST_PATH_MAX_ENTRIES
        return inspection.list_path_max_entries


    def _window(self, since, until, cap):
        return resolve_window(
            since,
            until,
            self._store.oldest_host(),
            self._app.sample_interval_seconds,
            datetime.now(timezone.utc),
            cap,
        )

    def _points(self, metric, subject, window):
        if window["since_at"] is None:
            return []
        return self._store.host_points(
            metric, subject, window["since_at"], window["until_at"]
        )

    def _restarts(self, window):
        if window["since_at"] is None:
            return []
        return self._store.restarts(window["since_at"], window["until_at"])

    def _filesystems(self, window):
        rows = []
        for path in self._host.monitored_filesystems:
            rows.append(
                {
                    "path": path,
                    "fs_used_percent": gauge_aggregate(
                        self._points("fs_used_percent", path, window),
                        window["expected"],
                    ),
                }
            )
        return rows

    def _groups(self, metrics, window):
        if window["since_at"] is None:
            return []
        rows = []
        for name in self._store.host_subjects(
            metrics, window["since_at"], window["until_at"]
        ):
            row = {"name": name}
            kept = False
            for metric in metrics:
                body = counter_aggregate(
                    self._points(metric, name, window), window["expected"]
                )
                if body is not None:
                    row[metric] = body
                    kept = True
            if kept:
                rows.append(row)
        return rows

    def _current(self):
        row = self._store.latest_host_sample()
        if row is None:
            return {
                "service_name": self._name,
                "hostname": socket.gethostname(),
                "boot_id": None,
                "uptime_seconds": None,
                "cpu_count": None,
                "memory_total_bytes": None,
                "swap_total_bytes": None,
                "sampled_at": None,
            }
        return {
            "service_name": self._name,
            "hostname": row["hostname"],
            "boot_id": row["boot_id"],
            "uptime_seconds": _stored_number(row["uptime_seconds"]),
            "cpu_count": row["cpu_count"],
            "memory_total_bytes": row["memory_total_bytes"],
            "swap_total_bytes": row["swap_total_bytes"],
            "sampled_at": row["at"],
        }

    def _cpu_points(self, raw, points):
        if not all(key in raw for key in _CPU):
            return
        if self._cpu is not None:
            total_delta = raw["cpu_total"] - self._cpu[0]
            idle_delta = raw["cpu_idle"] - self._cpu[1]
            wait_delta = raw["cpu_iowait"] - self._cpu[2]
            if total_delta > 0 and idle_delta >= 0 and wait_delta >= 0:
                points.append(
                    ("cpu_percent", "", (total_delta - idle_delta) / total_delta * 100)
                )
                points.append(
                    ("cpu_iowait_percent", "", wait_delta / total_delta * 100)
                )
        self._cpu = (raw["cpu_total"], raw["cpu_idle"], raw["cpu_iowait"])

    def _delta(self, metric, subject, value):
        key = (metric, subject)
        previous = self._counters.get(key)
        self._counters[key] = value
        if previous is None:
            return None
        delta = value - previous
        if delta < 0:
            return None
        return delta

    def _evaluate(self, hostname, mounts):
        disk = self._disk_alerts()
        current_high = {}
        current_unavailable = {}
        usage_by_path = {}
        for path in self._host.monitored_filesystems:
            mount = mounts[path]
            error = mount.get("error")
            if error:
                current_unavailable[path] = error
                usage_by_path[path] = 0
                continue
            used_percent = int(mount["used_percent"])
            usage_by_path[path] = used_percent
            severity = severity_for_usage(
                used_percent,
                disk.warning_used_percent,
                disk.critical_used_percent,
            )
            if severity is not None:
                current_high[path] = severity
        alerts = []
        for path in list(self._open_high):
            if path not in current_high:
                alerts.append(
                    self._high_alert(
                        path,
                        hostname,
                        usage_by_path.get(path, 0),
                        "low",
                        "recovered",
                    )
                )
        for path in list(self._open_unavailable):
            if path not in current_unavailable:
                alerts.append(
                    self._unavailable_alert(path, hostname, "", "low", "recovered")
                )
        next_high = {}
        for path, severity in current_high.items():
            previous = self._open_high.get(path)
            if previous is not None and previous["severity"] == severity:
                next_high[path] = previous
                continue
            alert = self._high_alert(
                path, hostname, usage_by_path[path], severity, "open"
            )
            alerts.append(alert)
            next_high[path] = {"severity": severity, "alert": alert}
        next_unavailable = {}
        for path, error in current_unavailable.items():
            previous = self._open_unavailable.get(path)
            if previous is not None:
                next_unavailable[path] = previous
                continue
            alert = self._unavailable_alert(
                path, hostname, error, SEVERITY_CRITICAL, "open"
            )
            alerts.append(alert)
            next_unavailable[path] = {"alert": alert}
        self._open_high = next_high
        self._open_unavailable = next_unavailable
        return alerts

    def _expires_at(self, occurred_at):
        hours = self._disk_alerts().alert_ttl_hours
        if hours is not None and hours > 0:
            return occurred_at + timedelta(hours=hours)
        return None

    def _high_alert(self, path, hostname, used_percent, severity, resolution):
        disk = self._disk_alerts()
        if resolution == "open":
            title = "%s on %s disk occupation high" % (path, self._name)
        else:
            title = "%s on %s disk occupation recovered" % (path, self._name)
        occurred_at = datetime.now(timezone.utc)
        return NormalizedAlert(
            alert_id="disk:%s:%s" % (self._name, path),
            source=self._name,
            category=disk.category,
            event_type=DISK_SPACE_HIGH,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "host": self._name,
                "hostname": hostname,
                "path": path,
                "used_percent": used_percent,
                "warning_used_percent": disk.warning_used_percent,
                "critical_used_percent": disk.critical_used_percent,
                "severity": severity,
                "resolution": resolution,
            },
            expires_at=self._expires_at(occurred_at),
        )

    def _unavailable_alert(self, path, hostname, error, severity, resolution):
        if resolution == "open":
            title = "%s on %s disk path unavailable" % (path, self._name)
        else:
            title = "%s on %s disk path recovered" % (path, self._name)
        occurred_at = datetime.now(timezone.utc)
        return NormalizedAlert(
            alert_id="disk:%s:%s:unavailable" % (self._name, path),
            source=self._name,
            category=self._disk_alerts().category,
            event_type=DISK_PATH_UNAVAILABLE,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "host": self._name,
                "hostname": hostname,
                "path": path,
                "error": error,
                "severity": severity,
                "resolution": resolution,
            },
            expires_at=self._expires_at(occurred_at),
        )


def _stored_number(value):
    if value is None:
        return None
    return number(value)
