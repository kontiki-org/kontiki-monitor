@kontiki_host
Feature: Search names and content under a browse allowlist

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
            filename: "[CURRENT_DIR]/kontiki-host-search.log"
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

  Scenario: search returns path, line and excerpt for content matches
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": "app.conf",
          "type": "file",
          "content": "listen = 8080\nworkers = 2\n"
        },
        {
          "path": "src",
          "type": "dir"
        },
        {
          "path": "src/main.py",
          "type": "file",
          "content": "PORT = 8080\nprint(PORT)\n"
        },
        {
          "path": "README.md",
          "type": "file",
          "content": "no hit here\n"
        }
      ]
      """
    When I call the RPC search on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "pattern": "8080"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "pattern": "8080",
        "matches": [
          {
            "path": "[CURRENT_DIR]/inspect/browse/app.conf",
            "line": 1,
            "excerpt": "listen = 8080"
          },
          {
            "path": "[CURRENT_DIR]/inspect/browse/src/main.py",
            "line": 1,
            "excerpt": "PORT = 8080"
          }
        ],
        "truncated": false
      }
      """

  Scenario: search rejects a path outside browse_paths
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/usage"
      """
      [
        {
          "path": "notes.txt",
          "type": "file",
          "content": "8080\n"
        }
      ]
      """
    When I call the RPC search on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage",
        "pattern": "8080"
      }
      """
    Then the kontiki-host RPC call fails with a PATH_NOT_ALLOWED
      """
      {
        "code": "PATH_NOT_ALLOWED",
        "message": "Path is outside the inspection allowlist."
      }
      """

  Scenario: search skips sensitive files
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": ".env",
          "type": "file",
          "content": "SECRET=8080\n"
        },
        {
          "path": "app.conf",
          "type": "file",
          "content": "listen = 8080\n"
        }
      ]
      """
    When I call the RPC search on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "pattern": "8080"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse",
        "pattern": "8080",
        "matches": [
          {
            "path": "[CURRENT_DIR]/inspect/browse/app.conf",
            "line": 1,
            "excerpt": "listen = 8080"
          }
        ],
        "truncated": false
      }
      """
