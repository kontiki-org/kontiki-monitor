import logging

from aiohttp import web
from boomerang_contracts.alert.catalog import AlertConnectorCatalog
from boomerang_contracts.alert.normalized import ALERT_NORMALIZED_EVENT, NormalizedAlert
from kontiki.messaging import AmqpDisconnectedError, Messenger, on_event, rpc
from kontiki.task.task import task
from kontiki.web.web import http

from kontiki_monitor.config import KontikiMonitorServiceConfig
from kontiki_monitor.delegates.catalog import CatalogDelegate
from kontiki_monitor.delegates.exceptions import (
    REGISTRY_EVENT_EXCEPTION_RECORDED,
    ExceptionsDelegate,
)
from kontiki_monitor.delegates.fleet import (
    FLEET_POLL_INTERVAL_CONFIG_KEY,
    FleetDelegate,
)
from kontiki_monitor.delegates.lifecycle import (
    REGISTRY_EVENT_INSTANCE_DEREGISTERED,
    REGISTRY_EVENT_INSTANCE_REGISTERED,
    REGISTRY_EVENT_INSTANCE_STATUS_CHANGED,
    LifecycleDelegate,
)
from kontiki_monitor.delegates.sentinel import (
    SENTINEL_HEARTBEAT_TICK_SECONDS,
    SentinelDelegate,
)
from kontiki_monitor.delegates.silences import (
    InvalidServiceName,
    Silence,
    SilenceClear,
    SilencesDelegate,
)
from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME


class KontikiMonitorService:
    name = KONTIKI_MONITOR_SERVICE_NAME
    config_model = KontikiMonitorServiceConfig
    silences = SilencesDelegate()
    fleet = FleetDelegate()
    exceptions = ExceptionsDelegate()
    sentinel = SentinelDelegate()
    lifecycle = LifecycleDelegate()
    catalog = CatalogDelegate()
    messenger = Messenger()

    @rpc
    async def get_alert_subscription_catalog(self) -> AlertConnectorCatalog:
        """Return the registry alert types and the criteria a subscription can match."""
        return self.catalog.get_alert_subscription_catalog()

    @rpc(errors=[InvalidServiceName])
    async def add_silence(self, service_name: str) -> Silence:
        """Silence a service and drop its open fleet and exception alerts."""
        return self.silences.add(service_name)

    @rpc(errors=[InvalidServiceName])
    async def clear_silence(self, service_name: str) -> SilenceClear:
        """Clear the silence for a service. cleared is false when none was set."""
        return self.silences.clear(service_name)

    @rpc
    async def list_silences(self) -> list[Silence]:
        """Return the silenced service names, sorted by service_name."""
        return self.silences.list()

    @rpc
    async def list_open_alerts(self) -> list[NormalizedAlert]:
        """Return the open fleet, exception, and sentinel alerts, sorted by alert_id."""
        alerts = []
        alerts.extend(self.fleet.list_open_alerts())
        alerts.extend(self.exceptions.list_open_alerts())
        alerts.extend(self.sentinel.list_open_alerts())
        return sorted(alerts, key=lambda alert: alert.alert_id)

    @on_event(REGISTRY_EVENT_INSTANCE_REGISTERED)
    async def on_instance_registered(self, payload):
        """Publish instance_registered when a registry instance registers."""
        await self._publish_normalized_alert(
            REGISTRY_EVENT_INSTANCE_REGISTERED, payload
        )

    @on_event(REGISTRY_EVENT_INSTANCE_DEREGISTERED)
    async def on_instance_deregistered(self, payload):
        """Publish instance_unregistered when a registry instance leaves."""
        await self._publish_normalized_alert(
            REGISTRY_EVENT_INSTANCE_DEREGISTERED, payload
        )

    @on_event(REGISTRY_EVENT_INSTANCE_STATUS_CHANGED)
    async def on_instance_status_changed(self, payload):
        """Publish instance_state_changed when a registry instance changes state."""
        await self._publish_normalized_alert(
            REGISTRY_EVENT_INSTANCE_STATUS_CHANGED, payload
        )

    @on_event(REGISTRY_EVENT_EXCEPTION_RECORDED)
    async def on_exception_recorded(self, payload):
        """Open exception_recorded on a new fingerprint and recover quiet ones."""
        alerts = self.exceptions.observe(payload)
        for alert in alerts:
            logging.info(
                "Publishing exception alert.normalized alert_id=%s resolution=%s",
                alert.alert_id,
                alert.attributes.get("resolution"),
            )
            await self._publish_alert_normalized(alert)

    @task(interval=FLEET_POLL_INTERVAL_CONFIG_KEY, immediate=False)
    async def poll_fleet_state(self):
        """Publish fleet alerts when an expected service is missing or short."""
        alerts = await self.fleet.build_alerts()
        for alert in alerts:
            logging.info(
                "Publishing fleet alert.normalized event_type=%s alert_id=%s "
                "resolution=%s",
                alert.event_type,
                alert.alert_id,
                alert.attributes.get("resolution"),
            )
            await self._publish_alert_normalized(alert)

    @task(interval=SENTINEL_HEARTBEAT_TICK_SECONDS, immediate=False)
    async def poll_sentinel_heartbeat(self):
        """Post the sentinel heartbeat. Three failures open sentinel_unreachable."""
        alerts = await self.sentinel.poll()
        for alert in alerts:
            logging.info(
                "Publishing sentinel alert.normalized alert_id=%s resolution=%s",
                alert.alert_id,
                alert.attributes.get("resolution"),
            )
            await self._publish_alert_normalized(alert)

    @task(interval=FLEET_POLL_INTERVAL_CONFIG_KEY, immediate=False)
    async def poll_exception_fingerprints(self):
        """Recover exception fingerprints that stayed quiet past the threshold."""
        alerts = self.exceptions.sweep()
        for alert in alerts:
            logging.info(
                "Publishing exception recover alert.normalized alert_id=%s",
                alert.alert_id,
            )
            await self._publish_alert_normalized(alert)

    async def _publish_normalized_alert(self, registry_event_type, payload):
        alert = self.lifecycle.build_alert(registry_event_type, payload)
        if alert is None:
            return
        logging.info(
            "Publishing alert.normalized for registry event %s alert_id=%s",
            registry_event_type,
            alert.alert_id,
        )
        await self._publish_alert_normalized(alert)

    async def _publish_alert_normalized(self, alert):
        try:
            await self.messenger.publish(ALERT_NORMALIZED_EVENT, alert)
        except AmqpDisconnectedError:
            logging.warning(
                "Skipping alert.normalized publish while Messenger is disconnected "
                "alert_id=%s event_type=%s",
                alert.alert_id,
                alert.event_type,
            )

    # ------------------------------------------------------------
    # HTTP endpoints
    # ------------------------------------------------------------
    # Legacy
    # ------------------------------------------------------------

    @http("/silences", "GET")
    async def http_list_silences(self, request):
        _ = request
        return self.silences.list()

    @http("/silences", "POST")
    async def http_add_silence(self, request):
        try:
            body = await request.json()
        except Exception as err:
            raise web.HTTPBadRequest(reason="Invalid JSON body") from err
        if not isinstance(body, dict):
            raise web.HTTPBadRequest(reason="JSON object required")
        try:
            return self.silences.add(body.get("service_name"))
        except InvalidServiceName as err:
            raise web.HTTPBadRequest(reason=str(err)) from err

    @http("/silences/{service_name}", "DELETE")
    async def http_clear_silence(self, request, service_name):
        _ = request
        try:
            return self.silences.clear(service_name)
        except InvalidServiceName as err:
            raise web.HTTPBadRequest(reason=str(err)) from err
