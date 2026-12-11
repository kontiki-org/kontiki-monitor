@kontiki_host @disk
Feature: Detect high disk occupation as normalized alerts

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

  Scenario: Open disk_space_high at warning when occupation reaches the warning threshold
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 90      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 90,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "warning",
          "resolution": "open"
        },
        "expires_at": null
      }
      """

  Scenario: Do not re-publish while occupation stays in the warning band
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 90      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 90,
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
      | /mnt/root | 92      |
      | /mnt/var  | 40      |
    Then no "alert.normalized" event is published

  Scenario: Escalate the same alert to critical when occupation reaches the critical threshold
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 90      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 90,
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
      | /mnt/root | 95      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 95,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """

  Scenario: Do not re-publish while occupation stays at or above critical
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 95      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 95,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 97      |
      | /mnt/var  | 40      |
    Then no "alert.normalized" event is published

  Scenario: De-escalate severity to warning when occupation falls below critical but stays at or above warning
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 95      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 95,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 91      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 91,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "warning",
          "resolution": "open"
        },
        "expires_at": null
      }
      """

  Scenario: Recover disk_space_high when occupation falls below the warning threshold
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 90      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 90,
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
      | /mnt/root | 80      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "low",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation recovered",
        "body": "/mnt/root on edge-1 disk occupation recovered",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 80,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "low",
          "resolution": "recovered"
        },
        "expires_at": null
      }
      """

  Scenario: Publish no alert when all mounts stay below the warning threshold
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 80      |
      | /mnt/var  | 40      |
    Then no "alert.normalized" event is published

  Scenario: Open independent alerts per configured path
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 91      |
      | /mnt/var  | 96      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "warning",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 91,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "warning",
          "resolution": "open"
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

  Scenario: Open directly at critical when the first observation is already at or above critical
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 96      |
      | /mnt/var  | 40      |
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "disk:edge-1:/mnt/root",
        "source": "edge-1",
        "category": "kontiki.host",
        "event_type": "disk_space_high",
        "severity": "critical",
        "occurred_at": "*",
        "title": "/mnt/root on edge-1 disk occupation high",
        "body": "/mnt/root on edge-1 disk occupation high",
        "areas": [],
        "attributes": {
          "host": "edge-1",
          "hostname": "box-a7f2",
          "path": "/mnt/root",
          "used_percent": 96,
          "warning_used_percent": 90,
          "critical_used_percent": 95,
          "severity": "critical",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
