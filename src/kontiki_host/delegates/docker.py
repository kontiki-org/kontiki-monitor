# Docker inventory, consumption samples, and the events the daemon sent.
import logging
import time
from datetime import datetime, timedelta, timezone

from kontiki.delegate import ServiceDelegate

from kontiki_host.collect.docker import DockerClient
from kontiki_host.models import (
    MAX_SERIES_POINTS,
    ContainerNotFound,
    DockerDisabled,
    SubjectRequired,
    UnknownMetric,
    gauge_aggregate,
    number,
    resolve_window,
    stamp,
)
from kontiki_host.store import Store

_METRICS = frozenset(("cpu_percent", "mem_bytes"))


class DockerDelegate(ServiceDelegate):
    async def setup(self):
        self._app = self.container.settings.app
        self._docker = self._app.docker
        self._store = None
        self._client = None
        self._started = time.time()
        if self._docker is None:
            logging.info("Docker metrics source: off")
            return
        self._store = Store(self._app.sqlite_path)
        self._client = DockerClient(self._docker.socket)
        logging.info("Docker metrics source: %s", self._docker.socket)

    async def stop(self):
        if self._store is not None:
            self._store.close()

    def containers(self):
        self._require()
        usage = self._store.latest_docker_usage()
        containers = []
        for row in self._client.inventory():
            sample = usage.get(row["id"])
            if sample is None:
                cpu = None
                memory = None
            else:
                cpu = sample["cpu_percent"]
                memory = sample["memory_bytes"]
            row["cpu_percent"] = cpu
            row["memory_bytes"] = memory
            containers.append(row)
        return {
            "sampled_at": self._store.latest_docker_at(),
            "containers": containers,
        }

    def sample(self):
        self._require()
        at_text = stamp(datetime.now(timezone.utc))
        rows = self._client.sample_rows()
        for row in rows:
            self._store.add_docker_sample(at_text, row)
        self._follow_events()
        moment = datetime.fromisoformat(at_text)
        cutoff = stamp(moment - timedelta(hours=self._app.retention_hours))
        self._store.purge(cutoff)
        logging.info("docker sample at=%s containers=%s", at_text, len(rows))

    def container_summary(self, since, until):
        self._require()
        self._client.ping()
        window = self._window(since, until, cap=False)
        containers = []
        if window["since_at"] is not None:
            for container_id in self._store.docker_ids(
                window["since_at"], window["until_at"]
            ):
                samples = self._store.docker_samples(
                    container_id, window["since_at"], window["until_at"]
                )
                latest = samples[-1]
                containers.append(
                    {
                        "id": container_id,
                        "name": latest["name"],
                        "image": latest["image"],
                        "image_id": latest["image_id"],
                        "cpu_limit": _stored_number(latest["cpu_limit"]),
                        "memory_limit": latest["memory_limit"],
                        "cpu_percent": gauge_aggregate(
                            _column(samples, "cpu_percent"), window["expected"]
                        ),
                        "mem_bytes": gauge_aggregate(
                            _column(samples, "memory_bytes"), window["expected"]
                        ),
                    }
                )
        return _header(window, containers=containers)

    def container_series(self, metric, subject, since, until):
        self._require()
        self._client.ping()
        if metric not in _METRICS:
            raise UnknownMetric("Unknown metric.")
        if not subject:
            raise SubjectRequired("This metric requires a subject.")
        window = self._window(since, until, cap=True)
        points = []
        if window["since_at"] is not None:
            samples = self._store.docker_samples(
                subject, window["since_at"], window["until_at"]
            )
            column = "memory_bytes" if metric == "mem_bytes" else "cpu_percent"
            points = _column(samples, column)
        return {
            "retained_from": window["retained_from"],
            "since": window["since"],
            "until": window["until"],
            "covered": window["covered"],
            "count": len(points),
            "expected": window["expected"],
            "points": [{"at": at, "value": value} for at, value in points],
        }

    def container_events(self, since, until):
        self._require()
        self._client.ping()
        window = self._window(since, until, cap=False)
        events = []
        if window["since_at"] is not None:
            events = self._store.docker_events(window["since_at"], window["until_at"])
        truncated = len(events) > MAX_SERIES_POINTS
        if truncated:
            events = events[-MAX_SERIES_POINTS:]
        body = _header(window)
        body["truncated"] = truncated
        body["events"] = events
        return body

    def container_inspect(self, container_id):
        self._require()
        row = self._client.inspect(container_id)
        if row is None:
            raise ContainerNotFound("Container not found.")
        return row

    # -----
    # Internal
    # -----

    def _require(self):
        if self._docker is None:
            raise DockerDisabled("Docker is disabled.")

    def _window(self, since, until, cap):
        return resolve_window(
            since,
            until,
            self._store.oldest_docker(),
            self._app.sample_interval_seconds,
            datetime.now(timezone.utc),
            cap,
        )

    def _follow_events(self):
        latest = self._store.latest_docker_event_at()
        if latest is None:
            since = self._started
        else:
            since = datetime.fromisoformat(latest).timestamp()
        until = time.time()
        if until <= since:
            until = since + 1
        stored = 0
        for event in self._client.events(since, until):
            if self._store.add_docker_event(event):
                stored += 1
        if stored:
            logging.info("docker events stored=%s", stored)


def _header(window, containers=None):
    body = {
        "retained_from": window["retained_from"],
        "since": window["since"],
        "until": window["until"],
        "covered": window["covered"],
    }
    if containers is not None:
        body["containers"] = containers
    return body


def _column(samples, key):
    return [(row["at"], number(row[key])) for row in samples]


def _stored_number(value):
    if value is None:
        return None
    return number(value)
