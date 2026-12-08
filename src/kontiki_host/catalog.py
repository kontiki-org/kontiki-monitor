from boomerang_contracts.alert.catalog import (
    AlertCategoryCatalog,
    AlertConnectorCatalog,
    AlertCriterionDescriptor,
    AlertEventTypeCatalog,
)

from kontiki_host.config import HOST_CATEGORY

_HOST = AlertCriterionDescriptor(
    key="host",
    label="Host",
    operators=["eq", "contains"],
    value_kind="string",
)
_PATH = AlertCriterionDescriptor(
    key="path",
    label="Mount path",
    operators=["eq", "contains"],
    value_kind="string",
)
_SEVERITY = AlertCriterionDescriptor(
    key="severity",
    label="Severity",
    operators=["eq"],
    value_kind="string",
)


def build_alert_subscription_catalog(source_id, category=HOST_CATEGORY):
    return AlertConnectorCatalog(
        source_id=source_id,
        categories=[
            AlertCategoryCatalog(
                category=category,
                label="Kontiki Host",
                event_types=[
                    AlertEventTypeCatalog(
                        event_type="disk_space_high",
                        label="Disk occupation high",
                        criteria=[_HOST, _PATH, _SEVERITY],
                    ),
                    AlertEventTypeCatalog(
                        event_type="disk_path_unavailable",
                        label="Disk path unavailable",
                        criteria=[_HOST, _PATH],
                    ),
                ],
            )
        ],
    )


def empty_alert_subscription_catalog(source_id):
    return {"source_id": source_id, "categories": []}
