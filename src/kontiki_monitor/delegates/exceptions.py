"""Exception fingerprint open/recover edges for registry.exception.recorded."""

import hashlib
import logging
from datetime import datetime, timedelta, timezone

from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate

from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME

REGISTRY_EVENT_EXCEPTION_RECORDED = "registry.exception.recorded"

_EXCEPTION_RECORDED = "exception_recorded"


class ExceptionsDelegate(ServiceDelegate):
    """Exception fingerprint open/recover edges for registry.exception.recorded."""

    async def setup(self):
        monitor = self.container.settings.kontiki_monitor
        self.category = monitor.category
        self._ttl_hours = monitor.alert_ttl_hours
        self._recover_after_seconds = monitor.exception_recover_after_seconds
        self._recover_after = timedelta(seconds=self._recover_after_seconds)
        self._open = {}
        logging.info(
            "Exceptions configured category=%s ttl_hours=%s "
            "exception_recover_after_seconds=%s",
            self.category,
            self._ttl_hours,
            self._recover_after_seconds,
        )

    def list_open_alerts(self):
        alerts = [state["alert"] for state in self._open.values()]
        return sorted(alerts, key=lambda alert: alert.alert_id)

    def drop_service(self, service_name):
        name = _text(service_name)
        for key in list(self._open):
            if key[0] == name:
                del self._open[key]

    def observe(self, payload):
        if not isinstance(payload, dict):
            return []
        now = datetime.now(timezone.utc)
        silenced_names = self.container.silences.names()
        self._drop_silenced(silenced_names)

        service_name = _text(payload.get("service_name"))
        if not service_name or service_name in silenced_names:
            return []

        instance_id = _text(payload.get("instance_id"))
        if not instance_id:
            return []

        exception_type = _text(payload.get("exception_type"))
        message = _text(payload.get("message"))
        occurred_at = _parse_timestamp(payload.get("timestamp"))
        key = (service_name, exception_type, message)

        alerts = []
        previous = self._open.get(key)
        if previous is None:
            alert = self._build_alert(
                service_name=service_name,
                instance_id=instance_id,
                exception_type=exception_type,
                message=message,
                occurred_at=occurred_at,
                resolution="open",
            )
            alerts.append(alert)
            self._open[key] = {
                "service_name": service_name,
                "instance_id": instance_id,
                "exception_type": exception_type,
                "message": message,
                "last_seen": now,
                "alert": alert,
            }
        else:
            previous["instance_id"] = instance_id
            previous["last_seen"] = now
        alerts.extend(self.sweep(now=now, skip_key=key))
        return alerts

    def sweep(self, now=None, skip_key=None):
        if now is None:
            now = datetime.now(timezone.utc)
        alerts = []
        for key, state in list(self._open.items()):
            if skip_key is not None and key == skip_key:
                continue
            if now - state["last_seen"] < self._recover_after:
                continue
            alerts.append(
                self._build_alert(
                    service_name=state["service_name"],
                    instance_id=state["instance_id"],
                    exception_type=state["exception_type"],
                    message=state["message"],
                    occurred_at=now,
                    resolution="recovered",
                )
            )
            del self._open[key]
        return alerts

    def _drop_silenced(self, silenced_names):
        for key in list(self._open):
            if key[0] in silenced_names:
                del self._open[key]

    def _build_alert(
        self,
        service_name,
        instance_id,
        exception_type,
        message,
        occurred_at,
        resolution,
    ):
        if resolution == "open":
            severity = "severe"
        else:
            severity = "low"
        title = "%s exception recorded" % service_name
        if exception_type:
            title = "%s %s" % (service_name, exception_type)
        body = message or title
        attributes = {
            "service_name": service_name,
            "instance_id": instance_id,
            "resolution": resolution,
        }
        if exception_type:
            attributes["exception_type"] = exception_type
        expires_at = None
        if self._ttl_hours is not None and self._ttl_hours > 0:
            expires_at = occurred_at + timedelta(hours=self._ttl_hours)
        return NormalizedAlert(
            alert_id=_exception_alert_id(service_name, exception_type, message),
            source=KONTIKI_MONITOR_SERVICE_NAME,
            category=self.category,
            event_type=_EXCEPTION_RECORDED,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=body,
            areas=[],
            attributes=attributes,
            expires_at=expires_at,
        )


def _parse_timestamp(value):
    if isinstance(value, datetime):
        if value.tzinfo is None:
            return value.replace(tzinfo=timezone.utc)
        return value
    if isinstance(value, str):
        text = value.strip()
        if text.endswith("Z"):
            text = text[:-1] + "+00:00"
        parsed = datetime.fromisoformat(text)
        if parsed.tzinfo is None:
            return parsed.replace(tzinfo=timezone.utc)
        return parsed
    return datetime.now(timezone.utc)


def _text(value):
    if value is None:
        return ""
    return str(value).strip()


def _exception_alert_id(service_name, exception_type, message):
    digest = hashlib.sha256(
        ("%s\0%s" % (exception_type, message)).encode("utf-8")
    ).hexdigest()
    return "exception:%s:%s" % (service_name, digest[:12])
