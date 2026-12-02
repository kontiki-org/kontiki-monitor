# Kontiki monitor configuration: fleet expectations, silences, and sentinel.
#
# Example (all fields):
#
# kontiki_monitor:
#   category: kontiki.registry
#   poll_interval_seconds: 30
#   alert_ttl_hours: null
#   expected_services:
#     my-api-service:
#       min_active: 1
#   exception_recover_after_seconds: 300
#   silences_path: silences.json
#   sentinel:
#     url: https://sentinel.example/watchdogs/prod/heartbeat
#     token: change-me
#     interval_seconds: 60

from pydantic import BaseModel, ConfigDict, Field, field_validator

REGISTRY_CATEGORY = "kontiki.registry"


class ExpectedService(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    min_active: int = Field(default=1, ge=1)


class SentinelConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    url: str
    token: str
    interval_seconds: int = Field(default=60, ge=1)

    @field_validator("url", "token")
    @classmethod
    def not_blank(cls, value, info):
        value = value.strip()
        if not value:
            raise ValueError(
                "kontiki_monitor.sentinel.%s is required" % info.field_name
            )
        return value


class KontikiMonitorConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    category: str = REGISTRY_CATEGORY
    poll_interval_seconds: int = Field(ge=1)
    alert_ttl_hours: int | float | None = None
    expected_services: dict[str, ExpectedService] = Field(default_factory=dict)
    exception_recover_after_seconds: int = Field(default=300, ge=0)
    silences_path: str = "silences.json"
    sentinel: SentinelConfig | None = None

    @field_validator("category", "silences_path")
    @classmethod
    def not_blank(cls, value, info):
        value = value.strip()
        if not value:
            raise ValueError("kontiki_monitor.%s is required" % info.field_name)
        return value

    @field_validator("expected_services")
    @classmethod
    def service_names(cls, value):
        cleaned = {}
        for name, spec in value.items():
            text = name.strip()
            if not text:
                raise ValueError(
                    "kontiki_monitor.expected_services names must not be blank"
                )
            cleaned[text] = spec
        return cleaned


class KontikiMonitorServiceConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    kontiki_monitor: KontikiMonitorConfig
