@kontiki_host
Feature: Filesystem inspection stays off without allowlists

  Scenario: Without an inspection block the four RPCs answer DISABLED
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
            filename: "[CURRENT_DIR]/kontiki-host-inspection-disabled.log"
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
      """
    When I call the RPC list_path on the kontiki-host with the following arguments
      """
      {
        "scope": "disk_usage",
        "path": "[CURRENT_DIR]/inspect/usage"
      }
      """
    Then the kontiki-host RPC call fails with a DISK_USAGE_DISABLED
      """
      {
        "code": "DISK_USAGE_DISABLED",
        "message": "Disk usage inspection is disabled."
      }
      """
    When I call the RPC disk_top on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage"
      }
      """
    Then the kontiki-host RPC call fails with a DISK_USAGE_DISABLED
      """
      {
        "code": "DISK_USAGE_DISABLED",
        "message": "Disk usage inspection is disabled."
      }
      """
    When I call the RPC list_path on the kontiki-host with the following arguments
      """
      {
        "scope": "browse",
        "path": "[CURRENT_DIR]/inspect/browse"
      }
      """
    Then the kontiki-host RPC call fails with a BROWSE_DISABLED
      """
      {
        "code": "BROWSE_DISABLED",
        "message": "Browse inspection is disabled."
      }
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 1,
        "end_line": 10
      }
      """
    Then the kontiki-host RPC call fails with a BROWSE_DISABLED
      """
      {
        "code": "BROWSE_DISABLED",
        "message": "Browse inspection is disabled."
      }
      """
    When I call the RPC search on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "pattern": "listen"
      }
      """
    Then the kontiki-host RPC call fails with a BROWSE_DISABLED
      """
      {
        "code": "BROWSE_DISABLED",
        "message": "Browse inspection is disabled."
      }
      """

  Scenario: An empty disk_usage_paths list disables only disk usage RPCs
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
            filename: "[CURRENT_DIR]/kontiki-host-inspection-disabled.log"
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
            disk_usage_paths: []
            browse_paths:
              - "[CURRENT_DIR]/inspect/browse"
      """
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
        "path": "[CURRENT_DIR]/inspect/usage"
      }
      """
    Then the kontiki-host RPC call fails with a DISK_USAGE_DISABLED
      """
      {
        "code": "DISK_USAGE_DISABLED",
        "message": "Disk usage inspection is disabled."
      }
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 1,
        "end_line": 1
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 1,
        "end_line": 1,
        "lines": [
          "listen = 8080"
        ],
        "truncated": false
      }
      """

  Scenario: An empty browse_paths list disables only browse RPCs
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
            filename: "[CURRENT_DIR]/kontiki-host-inspection-disabled.log"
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
            browse_paths: []
      """
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/usage"
      """
      [
        {
          "path": "cache",
          "type": "dir"
        },
        {
          "path": "cache/blob",
          "type": "file",
          "allocated_bytes": 8192
        }
      ]
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 1,
        "end_line": 1
      }
      """
    Then the kontiki-host RPC call fails with a BROWSE_DISABLED
      """
      {
        "code": "BROWSE_DISABLED",
        "message": "Browse inspection is disabled."
      }
      """
    When I call the RPC list_path on the kontiki-host with the following arguments
      """
      {
        "scope": "disk_usage",
        "path": "[CURRENT_DIR]/inspect/usage"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage",
        "scope": "disk_usage",
        "entries": [
          {
            "name": "cache",
            "type": "dir",
            "size_bytes": "*",
            "mtime": "*"
          }
        ],
        "truncated": false
      }
      """
