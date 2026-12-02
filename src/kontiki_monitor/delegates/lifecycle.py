import logging
from datetime import datetime, timedelta, timezone

from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate

from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME

REGISTRY_EVENT_INSTANCE_REGISTERED = "registry.instance.registered"
REGISTRY_EVENT_INSTANCE_DEREGISTERED = "registry.instance.deregistered"
REGISTRY_EVENT_INSTANCE_STATUS_CHANGED = "registry.instance.status_changed"

_INSTANCE_REGISTERED = "instance_registered"
_INSTANCE_UNREGISTERED = "instance_unregistered"
_INSTANCE_STATE_CHANGED = "instance_state_changed"


class LifecycleDelegate(ServiceDelegate):
    """Lifecycle alerts from Registry.instance.registered, .deregistered,
    .status_changed."""

    async def setup(self):
        monitor = self.container.settings.kontiki_monitor
        self.category = monitor.category
        self._ttl_hours = monitor.alert_ttl_hours
        logging.info(
            "Lifecycle configured category=%s ttl_hours=%s",
            self.category,
            self._ttl_hours,
        )

    def build_alert(self, registry_event_type, payload):
        if not isinstance(payload, dict):
            logging.warning(
                "Ignoring registry event %s with non-dict payload: %r",
                registry_event_type,
                payload,
            )
            return None
        service_name = payload.get("service_name")
        if self.container.silences.is_silenced(service_name):
            logging.info(
                "Dropping registry event %s for silenced service_name=%s",
                registry_event_type,
                service_name,
            )
            return None
        alert = self._map(registry_event_type, payload)
        if alert is None:
            logging.warning(
                "Ignoring unsupported or invalid registry event %s payload=%s",
                registry_event_type,
                payload,
            )
        return alert

    def _map(self, registry_event_type, payload):
        service_name = _text(payload.get("service_name"))
        instance_id = _text(payload.get("instance_id"))
        if not service_name or not instance_id:
            return None

        occurred_at = _parse_timestamp(payload.get("timestamp"))
        event_key = (registry_event_type or "").strip().lower()

        if event_key == REGISTRY_EVENT_INSTANCE_REGISTERED:
            host = _text(payload.get("host"))
            version = _text(payload.get("service_version"))
            attributes = {
                "service_name": service_name,
                "instance_id": instance_id,
            }
            if host:
                attributes["host"] = host
            if version:
                attributes["version"] = version
            title = "%s instance registered" % service_name
            if host:
                title = "%s on %s" % (title, host)
            body = title
            if version:
                body = "%s (version %s)." % (body, version)
            return self._build(
                event_type=_INSTANCE_REGISTERED,
                alert_id=(
                    "registry:%s:%s:registered:%s"
                    % (service_name, instance_id, occurred_at.isoformat())
                ),
                severity="low",
                occurred_at=occurred_at,
                title=title,
                body=body,
                attributes=attributes,
            )

        if event_key == REGISTRY_EVENT_INSTANCE_DEREGISTERED:
            title = "%s instance unregistered" % service_name
            return self._build(
                event_type=_INSTANCE_UNREGISTERED,
                alert_id=(
                    "registry:%s:%s:unregistered:%s"
                    % (service_name, instance_id, occurred_at.isoformat())
                ),
                severity="low",
                occurred_at=occurred_at,
                title=title,
                body=title,
                attributes={
                    "service_name": service_name,
                    "instance_id": instance_id,
                },
            )

        if event_key == REGISTRY_EVENT_INSTANCE_STATUS_CHANGED:
            previous_state = _text(payload.get("previous_status"))
            new_state = _text(payload.get("new_status"))
            if not previous_state or not new_state:
                return None
            reason = _text(payload.get("reason"))
            attributes = {
                "service_name": service_name,
                "instance_id": instance_id,
                "previous_state": previous_state,
                "new_state": new_state,
            }
            if reason:
                attributes["reason"] = reason
            title = "%s state %s → %s" % (service_name, previous_state, new_state)
            # All facts live in attributes (incl. optional reason); body == title
            # so Telegram does not repeat them under Message:.
            return self._build(
                event_type=_INSTANCE_STATE_CHANGED,
                alert_id=(
                    "registry:%s:%s:state:%s:%s:%s"
                    % (
                        service_name,
                        instance_id,
                        previous_state,
                        new_state,
                        occurred_at.isoformat(),
                    )
                ),
                severity=_severity_for_state_change(previous_state, new_state),
                occurred_at=occurred_at,
                title=title,
                body=title,
                attributes=attributes,
            )

        return None

    def _build(
        self, event_type, alert_id, severity, occurred_at, title, body, attributes
    ):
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


def _severity_for_state_change(previous_state, new_state):
    new = new_state.lower()
    if new == "down":
        return "critical"
    if new == "degraded":
        return "severe"
    if new == "active" and previous_state.lower() in {"degraded", "down"}:
        return "low"
    return "moderate"
