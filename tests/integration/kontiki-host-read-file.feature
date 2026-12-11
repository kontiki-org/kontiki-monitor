@kontiki_host
Feature: Read line ranges under a browse allowlist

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
            filename: "[CURRENT_DIR]/kontiki-host-read-file.log"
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

  Scenario: read_file returns the requested line interval
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": "app.conf",
          "type": "file",
          "content": "listen = 8080\nworkers = 2\ndebug = false\n"
        }
      ]
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 2,
        "end_line": 3
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/app.conf",
        "start_line": 2,
        "end_line": 3,
        "lines": [
          "workers = 2",
          "debug = false"
        ],
        "truncated": false
      }
      """

  Scenario: read_file rejects a binary file
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": "blob.bin",
          "type": "file",
          "content_base64": "AAECAwQ="
        }
      ]
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/blob.bin",
        "start_line": 1,
        "end_line": 10
      }
      """
    Then the kontiki-host RPC call fails with a NOT_TEXT_FILE
      """
      {
        "code": "NOT_TEXT_FILE",
        "message": "File is not text."
      }
      """

  Scenario: read_file rejects a sensitive file
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/browse"
      """
      [
        {
          "path": ".env",
          "type": "file",
          "content": "SECRET=value\n"
        }
      ]
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/browse/.env",
        "start_line": 1,
        "end_line": 10
      }
      """
    Then the kontiki-host RPC call fails with a SENSITIVE_PATH
      """
      {
        "code": "SENSITIVE_PATH",
        "message": "Path is excluded as sensitive."
      }
      """

  Scenario: read_file rejects a path outside browse_paths
    When the following filesystem tree exists under "[CURRENT_DIR]/inspect/usage"
      """
      [
        {
          "path": "notes.txt",
          "type": "file",
          "content": "not browsable\n"
        }
      ]
      """
    When I call the RPC read_file on the kontiki-host with the following arguments
      """
      {
        "path": "[CURRENT_DIR]/inspect/usage/notes.txt",
        "start_line": 1,
        "end_line": 1
      }
      """
    Then the kontiki-host RPC call fails with a PATH_NOT_ALLOWED
      """
      {
        "code": "PATH_NOT_ALLOWED",
        "message": "Path is outside the inspection allowlist."
      }
      """
