"""External sentinel heartbeat: Registry proof, then an empty POST."""

import logging
import time
from datetime import datetime, timedelta, timezone

import aiohttp
from boomerang_contracts.alert.normalized import NormalizedAlert
from kontiki.delegate import ServiceDelegate
from kontiki.registry import ServiceRegistryProxy

from kontiki_monitor.names import KONTIKI_MONITOR_SERVICE_NAME

# Fixed scheduler tick so monitors without a sentinel block still start.
# Send spacing is sentinel.interval_seconds.
SENTINEL_HEARTBEAT_TICK_SECONDS = 1
_FAILED_POSTS_BEFORE_OPEN = 3

_SENTINEL_UNREACHABLE = "sentinel_unreachable"
_SENTINEL_ALERT_ID = "sentinel:unreachable"
_POST_TIMEOUT_SECONDS = 10


class SentinelDelegate(ServiceDelegate):
    """External sentinel heartbeat: Registry proof, then an empty POST."""

    async def setup(self):
        monitor = self.container.settings.kontiki_monitor
        self.category = monitor.category
        self._ttl_hours = monitor.alert_ttl_hours
        sentinel = monitor.sentinel
        self._url = None
        self._token = None
        self._interval = None
        self._not_before = 0.0
        self._consecutive_failures = 0
        self._open = None
        if sentinel is not None:
            self._url = sentinel.url
            self._token = sentinel.token
            self._interval = sentinel.interval_seconds
        logging.info(
            "Sentinel configured category=%s ttl_hours=%s sentinel=%s",
            self.category,
            self._ttl_hours,
            self._url,
        )

    def list_open_alerts(self):
        if self._open is None:
            return []
        return [self._open]

    async def poll(self):
        if self._url is None:
            return []
        now = time.monotonic()
        if now < self._not_before:
            return []
        self._not_before = now + self._interval
        messenger = self.container.service_instance.messenger
        try:
            await ServiceRegistryProxy(messenger).get_services()
        except Exception as exc:
            logging.warning(
                "Sentinel heartbeat skipped; ServiceRegistry.get_services failed: %s",
                exc,
            )
            return []
        post_ok = await self._send_heartbeat()
        return self._observe(post_ok)

    def _observe(self, post_ok):
        if post_ok:
            self._consecutive_failures = 0
            if self._open is None:
                return []
            alert = self._build(resolution="recovered")
            self._open = None
            return [alert]
        self._consecutive_failures += 1
        if (
            self._consecutive_failures < _FAILED_POSTS_BEFORE_OPEN
            or self._open is not None
        ):
            return []
        alert = self._build(resolution="open")
        self._open = alert
        return [alert]

    def _build(self, resolution):
        if resolution == "open":
            severity = "critical"
            title = "sentinel unreachable"
        else:
            severity = "low"
            title = "sentinel recovered"
        occurred_at = datetime.now(timezone.utc)
        expires_at = None
        if self._ttl_hours is not None and self._ttl_hours > 0:
            expires_at = occurred_at + timedelta(hours=self._ttl_hours)
        return NormalizedAlert(
            alert_id=_SENTINEL_ALERT_ID,
            source=KONTIKI_MONITOR_SERVICE_NAME,
            category=self.category,
            event_type=_SENTINEL_UNREACHABLE,
            severity=severity,
            occurred_at=occurred_at,
            title=title,
            body=title,
            areas=[],
            attributes={
                "sentinel_url": self._url,
                "resolution": resolution,
            },
            expires_at=expires_at,
        )

    async def _send_heartbeat(self):
        headers = {"Authorization": "Bearer %s" % self._token}
        timeout = aiohttp.ClientTimeout(total=_POST_TIMEOUT_SECONDS)
        try:
            async with aiohttp.ClientSession(
                timeout=timeout,
                skip_auto_headers={"User-Agent", "Accept", "Content-Type"},
            ) as session:
                async with session.post(
                    self._url, data=b"", headers=headers
                ) as response:
                    await response.read()
                    status = response.status
        except (aiohttp.ClientError, TimeoutError) as exc:
            logging.warning(
                "Sentinel heartbeat POST failed url=%s error=%s", self._url, exc
            )
            return False
        if status < 200 or status >= 300:
            logging.warning(
                "Sentinel heartbeat POST failed url=%s status=%s", self._url, status
            )
            return False
        logging.info("Sentinel heartbeat POST url=%s status=%s", self._url, status)
        return True
