@kontiki_host @disk
Feature: Detect unavailable configured disk paths as normalized alerts

  Background:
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
            - /mnt/root
            - /mnt/var
          alerting:
            disk:
              category: kontiki.host
              poll_interval_seconds: 8
              warning_used_percent: 90
              critical_used_percent: 95
      """

  Scenario: Open disk_path_unavailable when a configured path cannot be read
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      No such file or directory
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path unavailable",
        "body": "/mnt/var on edge-1 disk path unavailable",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "No such file or directory",
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """

  Scenario: Do not re-publish disk_path_unavailable while the path stays unreadable
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      No such file or directory
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path unavailable",
        "body": "/mnt/var on edge-1 disk path unavailable",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "No such file or directory",
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      Permission denied
      """
    Then no "alert.normalized" event is published

  Scenario: Recover disk_path_unavailable when the path becomes readable again
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      No such file or directory
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path unavailable",
        "body": "/mnt/var on edge-1 disk path unavailable",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "No such file or directory",
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "low",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path recovered",
        "body": "/mnt/var on edge-1 disk path recovered",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "",
          "severity": "low",
          "resolution": "recovered"
        },
        "expires_at": null
      }
      """

  Scenario: Recover open disk_space_high then open disk_path_unavailable when the path becomes unreadable
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
      | /mnt/var  | 91      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk occupation high",
        "body": "/mnt/var on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "used_percent": 91,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "warning",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      No such file or directory
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "low",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk occupation recovered",
        "body": "/mnt/var on edge-1 disk occupation recovered",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "used_percent": 0,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "low",
          "resolution": "recovered"
        },
        "expires_at": null
      }
      """
    And an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path unavailable",
        "body": "/mnt/var on edge-1 disk path unavailable",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "No such file or directory",
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """

  Scenario: After path recover, open disk_space_high when occupation is already high
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
    And a disk usage poll observes path "/mnt/var" as unavailable with error
      """
      No such file or directory
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path unavailable",
        "body": "/mnt/var on edge-1 disk path unavailable",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "No such file or directory",
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
      | /mnt/var  | 96      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var:unavailable",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_path_unavailable",
        "severity": "low",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk path recovered",
        "body": "/mnt/var on edge-1 disk path recovered",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "error": "",
          "severity": "low",
          "resolution": "recovered"
        },
        "expires_at": null
      }
      """
    And an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/var",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/var on edge-1 disk occupation high",
        "body": "/mnt/var on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/var",
          "used_percent": 96,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
