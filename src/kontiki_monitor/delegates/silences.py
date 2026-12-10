"""On/off alert silences keyed by service_name, persisted as JSON."""

import json
import logging
import os
import tempfile
from typing import TypedDict

from kontiki.delegate import ServiceDelegate


class Silence(TypedDict):
    service_name: str


class SilenceClear(TypedDict):
    cleared: bool


class InvalidServiceName(Exception):
    code = "INVALID_SERVICE_NAME"


class SilencesDelegate(ServiceDelegate):
    """On/off alert silences keyed by service_name, persisted as JSON."""

    async def setup(self):
        self._path = self.container.settings.app.monitor.silences_path
        self._silenced = set()
        self._load()
        logging.info("Silences configured path=%s", self._path)

    def names(self):
        return set(self._silenced)

    def is_silenced(self, service_name):
        name = _normalize_service_name(service_name)
        if not name:
            return False
        return name in self._silenced

    def add(self, service_name) -> Silence:
        name = _normalize_service_name(service_name)
        if not name:
            raise InvalidServiceName("service_name is required")
        self._silenced.add(name)
        self._save()
        record: Silence = {"service_name": name}
        self.container.fleet.drop_service(name)
        self.container.exception_alerts.drop_service(name)
        logging.info("Silence added for service_name=%s", name)
        return record

    def clear(self, service_name) -> SilenceClear:
        name = _normalize_service_name(service_name)
        if not name:
            raise InvalidServiceName("service_name is required")
        cleared = name in self._silenced
        if cleared:
            self._silenced.remove(name)
        self._save()
        logging.info(
            "Silence clear for service_name=%s cleared=%s",
            service_name,
            cleared,
        )
        return {"cleared": cleared}

    def list(self) -> list[Silence]:
        return [{"service_name": name} for name in sorted(self._silenced)]

    def _load(self):
        if not os.path.isfile(self._path):
            logging.info(
                "Silences file missing path=%s; starting with empty set", self._path
            )
            return
        with open(self._path, encoding="utf-8") as handle:
            raw = json.load(handle)
        self._silenced = {
            _normalize_service_name(entry["service_name"]) for entry in raw
        }
        logging.info(
            "Loaded silences path=%s count=%s", self._path, len(self._silenced)
        )

    def _save(self):
        data = self.list()
        directory = os.path.dirname(os.path.abspath(self._path)) or "."
        os.makedirs(directory, exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(
            prefix=".silences-", suffix=".tmp", dir=directory
        )
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                json.dump(data, handle, indent=2)
                handle.write("\n")
            os.replace(tmp_path, self._path)
            tmp_path = None
        finally:
            if tmp_path and os.path.isfile(tmp_path):
                os.unlink(tmp_path)
        logging.info("Wrote silences path=%s count=%s", self._path, len(self._silenced))


def _normalize_service_name(service_name):
    if service_name is None:
        return ""
    return str(service_name).strip()
