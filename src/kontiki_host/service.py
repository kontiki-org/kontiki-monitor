import asyncio
import logging

from boomerang_contracts.alert.catalog import AlertConnectorCatalog
from boomerang_contracts.alert.normalized import ALERT_NORMALIZED_EVENT, NormalizedAlert
from kontiki.messaging import AmqpDisconnectedError, Messenger, rpc
from kontiki.task.task import task

from kontiki_host.config import ServiceConfig
from kontiki_host.delegates.docker import DockerDelegate
from kontiki_host.delegates.host import HostDelegate
from kontiki_host.models import (
    BrowseDisabled,
    ContainerNotFound,
    DiskUsageDisabled,
    DockerDisabled,
    DockerUnavailable,
    HostDisabled,
    NaiveTimestamp,
    NotTextFile,
    PathNotAllowed,
    ProcessNotFound,
    SensitivePath,
    SubjectRequired,
    UnknownMetric,
    WindowTooWide,
)
from kontiki_host.names import KONTIKI_HOST_SERVICE_NAME


class KontikiHostService:
    name = KONTIKI_HOST_SERVICE_NAME
    config_model = ServiceConfig
    # ServiceContainer.host is the machine hostname.
    machine = HostDelegate()
    docker = DockerDelegate()
    messenger = Messenger()

    @rpc
    async def get_alert_subscription_catalog(self) -> AlertConnectorCatalog:
        """Return disk alert types, or an empty catalog when disk alerts are off."""
        return self.machine.catalog()

    @rpc
    async def list_open_alerts(self) -> list[NormalizedAlert]:
        """Return the open disk alerts on this host, sorted by alert_id."""
        return self.machine.list_open_alerts()

    @rpc(errors=[HostDisabled, NaiveTimestamp])
    async def summary(self, since: str | None = None, until: str | None = None):
        """Return the current machine and the aggregates for one period."""
        return self.machine.summary(since, until)

    @rpc(
        errors=[
            HostDisabled,
            NaiveTimestamp,
            WindowTooWide,
            UnknownMetric,
            SubjectRequired,
        ]
    )
    async def series(
        self,
        metric: str,
        since: str | None = None,
        until: str | None = None,
        subject: str | None = None,
    ):
        """Return the stored points of one host metric."""
        return self.machine.series(metric, subject, since, until)

    @rpc(errors=[HostDisabled])
    async def zombie_processes(self):
        """Return zombies grouped by parent PID and executable name."""
        return self.machine.zombie_processes()

    @rpc(errors=[HostDisabled, ProcessNotFound])
    async def process(self, pid: int):
        """Return one process: parent, name, command, and namespace PID."""
        return self.machine.process(pid)

    @rpc(errors=[DiskUsageDisabled, BrowseDisabled, PathNotAllowed])
    async def list_path(self, path: str, scope: str):
        """Return the immediate entries of one allowlisted directory."""
        return await asyncio.to_thread(self.machine.list_path, path, scope)

    @rpc(errors=[DiskUsageDisabled, PathNotAllowed])
    async def disk_top(self, path: str):
        """Return the heaviest immediate children under a disk usage path."""
        return await asyncio.to_thread(self.machine.disk_top, path)

    @rpc(
        errors=[
            BrowseDisabled,
            PathNotAllowed,
            SensitivePath,
            NotTextFile,
        ]
    )
    async def read_file(self, path: str, start_line: int, end_line: int):
        """Return one line interval from an allowlisted text file."""
        return await asyncio.to_thread(
            self.machine.read_file, path, start_line, end_line
        )

    @rpc(errors=[BrowseDisabled, PathNotAllowed])
    async def search(self, path: str, pattern: str):
        """Search names and content under an allowlisted browse path."""
        return await asyncio.to_thread(self.machine.search, path, pattern)

    @rpc(errors=[DockerDisabled, DockerUnavailable])
    async def containers(self):
        """Return the current container inventory."""
        return self.docker.containers()

    @rpc(errors=[DockerDisabled, DockerUnavailable, NaiveTimestamp])
    async def container_summary(
        self, since: str | None = None, until: str | None = None
    ):
        """Return CPU and memory aggregates for containers that have samples."""
        return self.docker.container_summary(since, until)

    @rpc(
        errors=[
            DockerDisabled,
            DockerUnavailable,
            NaiveTimestamp,
            WindowTooWide,
            UnknownMetric,
            SubjectRequired,
        ]
    )
    async def container_series(
        self,
        metric: str,
        since: str | None = None,
        until: str | None = None,
        subject: str | None = None,
    ):
        """Return the stored points of one container metric."""
        return self.docker.container_series(metric, subject, since, until)

    @rpc(errors=[DockerDisabled, DockerUnavailable, NaiveTimestamp])
    async def container_events(
        self, since: str | None = None, until: str | None = None
    ):
        """Return the Docker events received in the period, newest 300 at most."""
        return self.docker.container_events(since, until)

    @rpc(errors=[DockerDisabled, DockerUnavailable, ContainerNotFound])
    async def container_inspect(self, container_id: str):
        """Return selective deployment fields for one container."""
        return self.docker.container_inspect(container_id)

    @task(
        interval="app.host.alerting.disk.poll_interval_seconds",
        immediate=True,
        enabled_if_present="app.host.alerting.disk",
    )
    async def poll_disk_usage(self):
        alerts = self.machine.build_disk_alerts()
        for alert in alerts:
            logging.info(
                "Publishing disk alert.normalized event_type=%s alert_id=%s "
                "resolution=%s severity=%s",
                alert.event_type,
                alert.alert_id,
                alert.attributes.get("resolution"),
                alert.severity,
            )
            await self._publish_alert_normalized(alert)

    @task(
        interval="app.sample_interval_seconds",
        immediate=True,
        enabled_if_present="app.host",
    )
    async def sample_host(self):
        self.machine.sample()

    @task(
        interval="app.sample_interval_seconds",
        immediate=True,
        enabled_if_present="app.docker",
    )
    async def sample_docker(self):
        self.docker.sample()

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
