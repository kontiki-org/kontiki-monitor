@kontiki_host
Feature: Rank heavy paths under a disk usage allowlist

  Background:
    Given the kontiki-host is running with the following configuration
      """
      kontiki:
        service_name: edge-1
        amqp:
          url: amqp://guest:guest@localhost/
        registration:
          disable: true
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
            filename: "[CURRENT_DIR]/kontiki-host-disk-top.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/host.sqlite"
        retention_hours: 168
        sample_interval_seconds: 60
        host:
          monitored_filesystems: []
          inspection:
            disk_usage_paths:
              - "[CURRENT_DIR]/inspect/usage"
            browse_paths:
              - "[CURRENT_DIR]/inspect/browse"
      """

  Scenario: disk_top ranks children by allocated bytes
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/usage"
      """
      [
        {
          "path": "small",
          "type": "file",
          "allocated_bytes": 4096
        },
        {
          "path": "logs",
          "type": "dir"
        },
        {
          "path": "logs/a.log",
          "type": "file",
          "allocated_bytes": 16384
        },
        {
          "path": "logs/b.log",
          "type": "file",
          "allocated_bytes": 8192
        },
        {
          "path": "cache",
          "type": "dir"
        },
        {
          "path": "cache/blob",
          "type": "file",
          "allocated_bytes": 65536
        }
      ]
      """
    When I call the RPC disk_top on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage",
        "entries": [
          {
            "path": "[CURRENT_DIR]/inspect/usage/cache",
            "allocated_bytes": 65536
          },
          {
            "path": "[CURRENT_DIR]/inspect/usage/logs",
            "allocated_bytes": 24576
          },
          {
            "path": "[CURRENT_DIR]/inspect/usage/small",
            "allocated_bytes": 4096
          }
        ],
        "truncated": false
      }
      """

  Scenario: disk_top rejects a path outside disk_usage_paths
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": "app.conf",
          "type": "file",
          "content": "listen = 8080\n"
        }
      ]
      """
    When I call the RPC disk_top on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse"
      }
      """
    Then the kontiki-host RPC call fails with a PATH_NOT_ALLOWED
      """
      {
        "code": "PATH_NOT_ALLOWED",
        "message": "Path is outside the inspection allowlist."
      }
      """
