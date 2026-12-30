@kontiki_host
Feature: Expose host disk subscription catalog via RPC

  Scenario: Return the subscription catalog for host disk alerts
    Given the kontiki-host is running with the following configuration
      """
      kontiki:
        service_name: edge-1
        amqp:
          url: amqp://guest:guest@localhost/
      logging:
        version: 1
        disable_existing_loggers: false
        formatters:
          default:
            format: "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
            datefmt: "%Y-%m-%d %H:%M:%S"
        handlers:
          file:
            class: logging.FileHandler
            formatter: default
            filename: /tmp/kontiki-host.log
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: /tmp/kontiki-host.sqlite
        retention_hours: 168
        sample_interval_seconds: 60
        host:
          monitored_filesystems:
            - /
          alerting:
            disk:
              category: kontiki.host
              poll_interval_seconds: 8
              warning_used_percent: 90
              critical_used_percent: 95
      """
    When I call the RPC get_alert_subscription_catalog on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "source_id": "edge-1",
        "categories": [
          {
            "category": "kontiki.host",
            "label": "Kontiki Host",
            "event_types": [
              {
                "event_type": "disk_space_high",
                "label": "Disk occupation high",
                "criteria": [
                  {
                    "key": "host",
                    "label": "Host",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "host"
                  },
                  {
                    "key": "path",
                    "label": "Mount path",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "path"
                  },
                  {
                    "key": "severity",
                    "label": "Severity",
                    "operators": ["eq"],
                    "value_kind": "string",
                    "attribute_key": "severity"
                  }
                ]
              },
              {
                "event_type": "disk_path_unavailable",
                "label": "Disk path unavailable",
                "criteria": [
                  {
                    "key": "host",
                    "label": "Host",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "host"
                  },
                  {
                    "key": "path",
                    "label": "Mount path",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "path"
                  }
                ]
              }
            ]
          }
        ]
      }
      """

  Scenario: An omitted category still publishes the catalog under kontiki.host
    Given the kontiki-host is running with the following configuration
      """
      kontiki:
        service_name: edge-1
        amqp:
          url: amqp://guest:guest@localhost/
      logging:
        version: 1
        disable_existing_loggers: false
        formatters:
          default:
            format: "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
            datefmt: "%Y-%m-%d %H:%M:%S"
        handlers:
          file:
            class: logging.FileHandler
            formatter: default
            filename: /tmp/kontiki-host.log
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: /tmp/kontiki-host.sqlite
        retention_hours: 168
        sample_interval_seconds: 60
        host:
          monitored_filesystems:
            - /
          alerting:
            disk:
              poll_interval_seconds: 8
              warning_used_percent: 90
              critical_used_percent: 95
      """
    When I call the RPC get_alert_subscription_catalog on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "source_id": "edge-1",
        "categories": [
          {
            "category": "kontiki.host",
            "label": "Kontiki Host",
            "event_types": [
              {
                "event_type": "disk_space_high",
                "label": "Disk occupation high",
                "criteria": [
                  {
                    "key": "host",
                    "label": "Host",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "host"
                  },
                  {
                    "key": "path",
                    "label": "Mount path",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "path"
                  },
                  {
                    "key": "severity",
                    "label": "Severity",
                    "operators": ["eq"],
                    "value_kind": "string",
                    "attribute_key": "severity"
                  }
                ]
              },
              {
                "event_type": "disk_path_unavailable",
                "label": "Disk path unavailable",
                "criteria": [
                  {
                    "key": "host",
                    "label": "Host",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "host"
                  },
                  {
                    "key": "path",
                    "label": "Mount path",
                    "operators": ["eq", "contains"],
                    "value_kind": "string",
                    "attribute_key": "path"
                  }
                ]
              }
            ]
          }
        ]
      }
      """
