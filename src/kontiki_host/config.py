# Host service configuration: shared history, machine readings, disk alerts,
# filesystem inspection, Docker.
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
#     monitored_filesystems:
#       - /
#     alerting:
#       disk:
#         category: kontiki.host
#         poll_interval_seconds: 30
#         warning_used_percent: 90
#         critical_used_percent: 95
#         alert_ttl_hours: null
#     inspection:
#       disk_usage_paths:
#         - /var/lib/docker
#         - /var/log
#       browse_paths:
#         - /opt/kontiki
#         - /etc/kontiki
#       list_path_max_entries: 100
#   docker:
#     socket: unix:///var/run/docker.sock

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

HOST_CATEGORY = "kontiki.host"
DEFAULT_SAMPLE_INTERVAL_SECONDS = 60
DEFAULT_RETENTION_HOURS = 168
DEFAULT_LIST_PATH_MAX_ENTRIES = 100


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
            raise ValueError("app.host.alerting.disk.category is required")
        return value

    @model_validator(mode="after")
    def critical_at_least_warning(self):
        if self.critical_used_percent < self.warning_used_percent:
            raise ValueError(
                "app.host.alerting.disk.critical_used_percent must be >= "
                "warning_used_percent"
            )
        return self


class AlertingConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    disk: DiskConfig = None


class InspectionConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    disk_usage_paths: list[str] = Field(default_factory=list)
    browse_paths: list[str] = Field(default_factory=list)
    list_path_max_entries: int = Field(default=DEFAULT_LIST_PATH_MAX_ENTRIES, ge=1)

    @model_validator(mode="after")
    def clean_paths(self):
        self.disk_usage_paths = _clean_path_list(
            self.disk_usage_paths, "app.host.inspection.disk_usage_paths"
        )
        self.browse_paths = _clean_path_list(
            self.browse_paths, "app.host.inspection.browse_paths"
        )
        return self


class HostConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    proc_path: str = "/proc"
    net_path: str = "/proc/net"
    monitored_filesystems: list[str] = Field(default_factory=lambda: ["/"])
    alerting: AlertingConfig = None
    inspection: InspectionConfig = None

    @field_validator("proc_path", "net_path")
    @classmethod
    def path_not_blank(cls, value, info):
        value = value.strip()
        if not value:
            raise ValueError("app.host.%s is required" % info.field_name)
        return value

    @model_validator(mode="after")
    def monitored_when_disk_alerts(self):
        cleaned = _clean_path_list(
            self.monitored_filesystems, "app.host.monitored_filesystems"
        )
        self.monitored_filesystems = cleaned
        disk = None if self.alerting is None else self.alerting.disk
        if disk is not None and not self.monitored_filesystems:
            raise ValueError(
                "app.host.monitored_filesystems must list at least one path "
                "when alerting.disk is set"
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


# -----
# Internal
# -----


def _clean_path_list(paths, label):
    cleaned = []
    for item in paths:
        path = item.strip()
        if not path:
            raise ValueError("%s entries must not be blank" % label)
        cleaned.append(path)
    return cleaned
