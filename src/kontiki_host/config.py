# Host service configuration: shared history, machine readings, disk alerts, Docker.
#
# Example (all fields):
#
# app:
#   sqlite_path: /data/host.sqlite
#   retention_hours: 168
#   sample_interval_seconds: 60
#   host:
#     proc_path: /proc
#     net_path: /proc/net
#     filesystems:
#       - /
#     disk:
#       category: kontiki.host
#       poll_interval_seconds: 30
#       warning_used_percent: 90
#       critical_used_percent: 95
#       alert_ttl_hours: null
#   docker:
#     socket: unix:///var/run/docker.sock

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

HOST_CATEGORY = "kontiki.host"
DEFAULT_SAMPLE_INTERVAL_SECONDS = 60
DEFAULT_RETENTION_HOURS = 168


class DiskConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    poll_interval_seconds: int = Field(ge=1)
    warning_used_percent: int = Field(default=90, ge=1, le=100)
    critical_used_percent: int = Field(default=95, ge=1, le=100)
    category: str = HOST_CATEGORY
    alert_ttl_hours: int | float | None = None

    @field_validator("category")
    @classmethod
    def category_not_blank(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("app.host.disk.category is required")
        return value

    @model_validator(mode="after")
    def critical_at_least_warning(self):
        if self.critical_used_percent < self.warning_used_percent:
            raise ValueError(
                "app.host.disk.critical_used_percent must be >= warning_used_percent"
            )
        return self


class HostConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    proc_path: str = "/proc"
    net_path: str = "/proc/net"
    filesystems: list[str] = Field(default_factory=lambda: ["/"])
    disk: DiskConfig = None

    @field_validator("proc_path", "net_path")
    @classmethod
    def path_not_blank(cls, value, info):
        value = value.strip()
        if not value:
            raise ValueError("app.host.%s is required" % info.field_name)
        return value

    @model_validator(mode="after")
    def filesystems_when_disk(self):
        cleaned = []
        for item in self.filesystems:
            path = item.strip()
            if not path:
                raise ValueError("app.host.filesystems entries must not be blank")
            cleaned.append(path)
        self.filesystems = cleaned
        if self.disk is not None and not self.filesystems:
            raise ValueError(
                "app.host.filesystems must list at least one path when disk is set"
            )
        return self


class DockerConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    socket: str = Field(min_length=1)

    @field_validator("socket")
    @classmethod
    def socket_not_blank(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("app.docker.socket is required")
        return value


class AppConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    sqlite_path: str = Field(min_length=1)
    retention_hours: int = Field(default=DEFAULT_RETENTION_HOURS, ge=1)
    sample_interval_seconds: int = Field(default=DEFAULT_SAMPLE_INTERVAL_SECONDS, ge=1)
    host: HostConfig = None
    docker: DockerConfig = None

    @field_validator("sqlite_path")
    @classmethod
    def sqlite_not_blank(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("app.sqlite_path is required")
        return value


class ServiceConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    app: AppConfig


def ensure_sample_interval(config):
    app = config.setdefault("app", {})
    app.setdefault("sample_interval_seconds", DEFAULT_SAMPLE_INTERVAL_SECONDS)
