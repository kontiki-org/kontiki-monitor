import logging
from typing import Literal

from boomerang_contracts.alert.catalog import AlertConnectorCatalog
from boomerang_contracts.alert.normalized import ALERT_NORMALIZED_EVENT, NormalizedAlert
from kontiki.messaging import AmqpDisconnectedError, Messenger, on_event, rpc
from kontiki.task.task import task

from kontiki_monitor.config import ServiceConfig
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
from kontiki_monitor.journal.delegate import (
    AnalysisDisabled,
    EmptyInstructions,
    JournalDelegate,
    ReportNotFound,
    ReportNotReady,
)
from kontiki_monitor.models import Scope
from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME
from kontiki_monitor.registry import LogsDisabled, RegistryDelegate


class KontikiMonitorService:
    name = KONTIKI_MONITOR_SERVICE_NAME
    config_model = ServiceConfig
    silences = SilencesDelegate()
    fleet = FleetDelegate()
    exception_alerts = ExceptionsDelegate()
    sentinel = SentinelDelegate()
    lifecycle = LifecycleDelegate()
    catalog = CatalogDelegate()
    messenger = Messenger()
    registry = RegistryDelegate(messenger)
    journal = JournalDelegate(messenger, registry)

    # ------------------------------------------------------------
    # Monitor
    # ------------------------------------------------------------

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
        alerts.extend(self.exception_alerts.list_open_alerts())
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
        alerts = self.exception_alerts.observe(payload)
        for alert in alerts:
            logging.info(
                "Publishing exception alert.normalized alert_id=%s resolution=%s",
                alert.alert_id,
                alert.attributes.get("resolution"),
            )
            await self._publish_alert_normalized(alert)
            await self.journal.note_alert(alert)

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
        alerts = self.exception_alerts.sweep()
        for alert in alerts:
            logging.info(
                "Publishing exception recover alert.normalized alert_id=%s",
                alert.alert_id,
            )
            await self._publish_alert_normalized(alert)

    # ------------------------------------------------------------
    # Observer
    # ------------------------------------------------------------

    @rpc
    async def census(self, scope: Scope, since: str | None, until: str | None):
        """List live instances in scope for a covered period."""
        return await self.registry.census(scope, since, until)

    @rpc
    async def exceptions(self, scope: Scope, since: str | None, until: str | None):
        """List exceptions in scope for a covered period."""
        return await self.registry.exceptions(scope, since, until)

    @rpc
    async def flows(self, scope: Scope, since: str | None, until: str | None):
        """Summarise flows that touch the scope in a covered period."""
        return await self.registry.flows(scope, since, until)

    @rpc
    async def flow(self, _id: str):
        """Return the hop tree of one flow without its context bodies."""
        return await self.registry.flow(_id)

    @rpc(errors=[LogsDisabled])
    async def log(self, _id: str):
        """Return the log lines of one flow."""
        return await self.registry.log(_id)

    @rpc(errors=[LogsDisabled])
    async def logs(self, scope: Scope, since: str | None, until: str | None):
        """Return log lines in scope for a period."""
        return await self.registry.logs(scope, since, until)

    @rpc
    async def failed_queues(self, scope: Scope):
        """List competing failed-queue counts in scope."""
        return await self.registry.failed_queues(scope)

    @rpc(errors=[AnalysisDisabled])
    async def analyze(
        self,
        scope: Scope,
        window: Literal["1h", "6h", "24h", "7d"],
        instructions: str,
    ):
        """Start a manual reading for one scope and window."""
        return await self.journal.open_run(
            origin="manual",
            scope=scope,
            window=window,
            instructions=instructions,
        )

    @rpc(errors=[AnalysisDisabled, ReportNotFound, ReportNotReady, EmptyInstructions])
    async def refine(self, run_id: str, instructions: str):
        """Revise one ready report. The new mission decides the synthesis."""
        return await self.journal.refine(run_id, instructions)

    @rpc(errors=[AnalysisDisabled])
    async def list_reports(self):
        """List journal reports, newest first."""
        return self.journal.list_reports()

    @rpc(errors=[AnalysisDisabled])
    async def get_report(self, run_id: str):
        """Return one journal report by id."""
        return self.journal.get_report(run_id)

    @rpc(errors=[AnalysisDisabled, ReportNotFound, ReportNotReady])
    async def delete_report(self, run_id: str):
        """Remove one finished report from the journal."""
        return self.journal.delete_report(run_id)

    @on_event("ai.run.completed", in_session=True)
    async def on_completed(self, payload):
        """Finish a pending run from a successful AI result."""
        await self.journal.complete(payload)

    @on_event("ai.run.failed", in_session=True)
    async def on_failed(self, payload):
        """Mark a pending run failed from the AI session."""
        await self.journal.fail(payload)

    @task(
        cron="app.observer.analysis.auto.scheduled.cron",
        use_config=True,
        enabled_if_present="app.observer.analysis.auto.scheduled",
    )
    async def auto(self):
        """Start the system auto reading from the last ready cursor."""
        if not self.journal.scheduled_enabled():
            return
        await self.journal.open_run(origin="auto")

    @task(
        interval="app.observer.analysis.recover_interval_seconds",
        immediate=True,
        enabled_if_present="app.observer.analysis",
    )
    async def recover(self):
        """Fail a run whose session never returns, so the next auto can start."""
        await self.journal.expire()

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
        await self.journal.note_alert(alert)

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
