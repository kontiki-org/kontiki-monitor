@kontiki_host
Feature: List one directory under an inspection allowlist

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
            filename: "[CURRENT_DIR]/kontiki-host-list-path.log"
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

  Scenario: list_path returns the immediate entries for scope disk_usage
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
        },
        {
          "path": "orphan.log",
          "type": "file",
          "content": "noise\n",
          "allocated_bytes": 4096
        },
        {
          "path": "link-to-cache",
          "type": "symlink",
          "target": "cache"
        }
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
            "name": "cache",
            "type": "dir",
            "size_bytes": "*",
            "mtime": "*"
          },
          {
            "name": "link-to-cache",
            "type": "symlink",
            "size_bytes": "*",
            "mtime": "*"
          },
          {
            "name": "orphan.log",
            "type": "file",
            "size_bytes": "*",
            "mtime": "*"
          }
        ],
        "truncated": false
      }
      """

  Scenario: list_path returns the immediate entries for scope browse
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": "app.conf",
          "type": "file",
          "content": "listen = 8080\n"
        },
        {
          "path": "src",
          "type": "dir"
        },
        {
          "path": "src/main.py",
          "type": "file",
          "content": "print(1)\n"
        }
      ]
      """
    When I call the RPC list_path on the kontiki-host with the following arguments
      """
      {
        "scope": "browse",
        "path": "[CURRENT_DIR]/inspect/browse"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "scope": "browse",
        "entries": [
          {
            "name": "app.conf",
            "type": "file",
            "size_bytes": "*",
            "mtime": "*"
          },
          {
            "name": "src",
            "type": "dir",
            "size_bytes": "*",
            "mtime": "*"
          }
        ],
        "truncated": false
      }
      """

  Scenario: list_path rejects a path outside the selected scope allowlist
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
    When I call the RPC list_path on the kontiki-host with the following arguments
      """
      {
        "scope": "disk_usage",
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
