# Host check configuration: disk paths, thresholds, and alert identity.
#
# Example (all fields):
#
# host_check:
#   host: local
#   paths:
#     - /
#   warning_used_percent: 90
#   critical_used_percent: 95
#   category: kontiki.host
#   poll_interval_seconds: 30
#   alert_ttl_hours: null

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from kontiki_host_check.catalog import HOST_CATEGORY


class HostCheckConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    host: str
    paths: list[str] = Field(min_length=1)
    warning_used_percent: int = Field(default=90, ge=1, le=100)
    critical_used_percent: int = Field(default=95, ge=1, le=100)
    category: str = HOST_CATEGORY
    poll_interval_seconds: int
    alert_ttl_hours: int | float | None = None

    @field_validator("host")
    @classmethod
    def host_not_blank(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("host_check.host is required")
        return value

    @field_validator("paths")
    @classmethod
    def paths_not_blank(cls, value):
        cleaned = []
        for item in value:
            path = item.strip()
            if not path:
                raise ValueError("host_check.paths must list at least one path")
            cleaned.append(path)
        return cleaned

    @model_validator(mode="after")
    def critical_at_least_warning(self):
        if self.critical_used_percent < self.warning_used_percent:
            raise ValueError(
                "host_check.critical_used_percent must be >= warning_used_percent"
            )
        return self


class HostCheckServiceConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    host_check: HostCheckConfig
