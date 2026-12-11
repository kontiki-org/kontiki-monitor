@kontiki_host @disk
Feature: Disk alert thresholds and category have defaults

  Scenario: Open disk_space_high at warning with the default thresholds and category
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
              poll_interval_seconds: 8
      """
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
