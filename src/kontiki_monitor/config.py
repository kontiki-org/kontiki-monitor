# Kontiki monitor configuration: fleet supervision and mesh investigation.
#
# Example (all fields):
#
# app:
#   monitor:
#     category: kontiki.registry
#     poll_interval_seconds: 30
#     alert_ttl_hours: null
#     expected_services:
#       my-api-service:
#         min_active: 1
#     exception_recover_after_seconds: 300
#     silences_path: silences.json
#     sentinel:
#       url: https://sentinel.example/watchdogs/prod/heartbeat
#       token: change-me
#       interval_seconds: 60
#   observer:
#     logs:
#       directory: /logs
#       max_lines: 200
#     analysis:
#       sqlite_path: /var/lib/kontiki-monitor/observer.sqlite
#       ai_profile: ops
#       run_timeout_seconds: 900
#       recover_interval_seconds: 60
#       auto:
#         on_incident: false
#         scheduled:
#           enabled: true
#           cron: "0 7 * * *"
#           prompt: /etc/kontiki-monitor/prompts/reading.md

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
            raise ValueError("app.monitor.sentinel.%s is required" % info.field_name)
        return value


class MonitorConfig(BaseModel):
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
            raise ValueError("app.monitor.%s is required" % info.field_name)
        return value

    @field_validator("expected_services")
    @classmethod
    def service_names(cls, value):
        cleaned = {}
        for name, spec in value.items():
            text = name.strip()
            if not text:
                raise ValueError(
                    "app.monitor.expected_services names must not be blank"
                )
            cleaned[text] = spec
        return cleaned


class LogsConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    directory: str = Field(min_length=1)
    max_lines: int = Field(gt=0)


class ScheduledConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    enabled: bool = True
    cron: str = Field(min_length=1)
    prompt: str = Field(min_length=1)


class AutoConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    on_incident: bool = False
    scheduled: ScheduledConfig = None


class AnalysisConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    sqlite_path: str = Field(min_length=1)
    ai_profile: str = Field(min_length=1)
    run_timeout_seconds: int = Field(gt=0)
    recover_interval_seconds: int = Field(gt=0)
    auto: AutoConfig = None


class ObserverConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    logs: LogsConfig = None
    analysis: AnalysisConfig = None


class AppConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    monitor: MonitorConfig
    observer: ObserverConfig = Field(default_factory=ObserverConfig)


class ServiceConfig(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    app: AppConfig
