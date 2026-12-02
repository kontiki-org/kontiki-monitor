"""Fleet expectation judgment from Registry.get_services snapshots."""

import logging
from datetime import datetime, timedelta, timezone

from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate
from kontiki.registry import ServiceRegistryProxy

from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME

_CONDITION_MISSING = "missing"
_CONDITION_INSUFFICIENT = "insufficient"

_EXPECTED_SERVICE_MISSING = "expected_service_missing"
_INSUFFICIENT_ACTIVE_INSTANCES = "insufficient_active_instances"

FLEET_POLL_INTERVAL_CONFIG_KEY = "kontiki_monitor.poll_interval_seconds"


class FleetDelegate(ServiceDelegate):
    """Fleet expectation judgment from Registry.get_services snapshots."""

    async def setup(self):
        monitor = self.container.settings.kontiki_monitor
        self.category = monitor.category
        self._ttl_hours = monitor.alert_ttl_hours
        self._expected = {
            name: spec.min_active for name, spec in monitor.expected_services.items()
        }
        # Open fleet alerts keyed by service name. In memory only.
        self._open = {}
        logging.info(
            "Fleet configured category=%s ttl_hours=%s expected_services=%s",
            self.category,
            self._ttl_hours,
            sorted(self._expected.keys()),
        )

    def list_open_alerts(self):
        alerts = [entry["alert"] for entry in self._open.values()]
        return sorted(alerts, key=lambda alert: alert.alert_id)

    def drop_service(self, service_name):
        self._open.pop(service_name, None)

    async def build_alerts(self):
        if not self._expected:
            return []
        messenger = self.container.service_instance.messenger
        try:
            services = await ServiceRegistryProxy(messenger).get_services()
        except Exception:
            logging.exception(
                "Fleet poll failed calling ServiceRegistry.get_services; skipping cycle"
            )
            return []
        return self._evaluate(services, self.container.silences.names())

    def _evaluate(self, services, silenced):
        if not isinstance(services, dict):
            services = {}
        silenced_names = set(silenced or [])
        for service_name in list(self._open):
            if service_name in silenced_names:
                del self._open[service_name]

        current = self._compute_open(services, silenced_names)
        alerts = []

        for service_name, entry in list(self._open.items()):
            kind = entry["kind"]
            if current.get(service_name) != kind:
                alerts.append(
                    self._build_alert(
                        service_name,
                        kind,
                        services,
                        resolution="recovered",
                    )
                )

        next_open = {}
        for service_name, kind in current.items():
            previous = self._open.get(service_name)
            if previous is not None and previous["kind"] == kind:
                next_open[service_name] = previous
                continue
            alert = self._build_alert(
                service_name,
                kind,
                services,
                resolution="open",
            )
            alerts.append(alert)
            next_open[service_name] = {"kind": kind, "alert": alert}

        self._open = next_open
        return alerts

    def _compute_open(self, services, silenced_names):
        open_conditions = {}
        for service_name, min_active in self._expected.items():
            if service_name in silenced_names:
                continue
            instances = _snapshot_for_service(services, service_name)
            if not instances:
                open_conditions[service_name] = _CONDITION_MISSING
                continue
            if _active_count(instances) < min_active:
                open_conditions[service_name] = _CONDITION_INSUFFICIENT
        return open_conditions

    def _build_alert(self, service_name, kind, services, resolution):
        min_active = self._expected[service_name]
        instances = _snapshot_for_service(services, service_name)
        active_count = _active_count(instances) if instances else 0
        observed = _observed_statuses(instances) if instances else ""

        if kind == _CONDITION_MISSING:
            event_type = _EXPECTED_SERVICE_MISSING
            alert_id = "fleet:%s:missing" % service_name
            if resolution == "open":
                severity = "critical"
                title = "%s missing from registry" % service_name
            else:
                severity = "low"
                title = "%s recovered" % service_name
        else:
            event_type = _INSUFFICIENT_ACTIVE_INSTANCES
            alert_id = "fleet:%s:insufficient" % service_name
            if resolution == "open":
                severity = "severe"
                title = "%s insufficient active instances" % service_name
            else:
                severity = "low"
                title = "%s recovered" % service_name

        occurred_at = datetime.now(timezone.utc)
        expires_at = None
        if self._ttl_hours is not None and self._ttl_hours > 0:
            expires_at = occurred_at + timedelta(hours=self._ttl_hours)

        return NormalizedAlert(
            alert_id=alert_id,
            source=KONTIKI_MONITOR_SERVICE_NAME,
            category=self.category,
            event_type=event_type,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "service_name": service_name,
                "min_active": min_active,
                "active_count": active_count,
                "observed_statuses": observed,
                "resolution": resolution,
            },
            expires_at=expires_at,
        )


def _active_count(instances):
    return sum(
        1
        for data in instances.values()
        if isinstance(data, dict) and data.get("status") == "active"
    )


def _observed_statuses(instances):
    parts = []
    for instance_id in sorted(instances.keys()):
        data = instances[instance_id]
        status = ""
        if isinstance(data, dict):
            status = str(data.get("status") or "")
        parts.append("%s=%s" % (instance_id, status))
    return ",".join(parts)


def _snapshot_for_service(services, service_name):
    raw = services.get(service_name)
    if not isinstance(raw, dict) or not raw:
        return {}
    return raw
