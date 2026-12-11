@kontiki_host
Feature: list_path truncates at list_path_max_entries

  Scenario: list_path truncates when the directory exceeds the entry budget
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
            filename: "[CURRENT_DIR]/kontiki-host-list-path-truncation.log"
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
            list_path_max_entries: 2
      """
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/usage"
      """
      [
        {"path": "a", "type": "file", "content": "x\n"},
        {"path": "b", "type": "file", "content": "x\n"},
        {"path": "c", "type": "file", "content": "x\n"}
      ]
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
            "name": "a",
            "type": "file",
            "size_bytes": "*",
            "mtime": "*"
          },
          {
            "name": "b",
            "type": "file",
            "size_bytes": "*",
            "mtime": "*"
          }
        ],
        "truncated": true
      }
      """
