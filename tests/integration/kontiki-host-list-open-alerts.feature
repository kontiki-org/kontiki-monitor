@kontiki_host @disk @list_open_alerts
Feature: List currently open disk alerts on kontiki-host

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

  Scenario: list_open_alerts is empty when occupation is below warning
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 40      |
      | /mnt/var  | 40      |
    Then no "alert.normalized" event is published
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      []
      """

  Scenario: Open disk_space_high appears in list_open_alerts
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
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      [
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
      ]
      """

  Scenario: Recovered disk_space_high is gone from list_open_alerts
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
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      []
      """

  Scenario: list_open_alerts returns every open disk alert sorted by alert_id
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 90      |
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
          "used_percent": 90,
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
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      [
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
        },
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
      ]
      """
