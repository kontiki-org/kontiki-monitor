@kontiki_host
Feature: Read one host series over a short window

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
            filename: "[CURRENT_DIR]/kontiki-host-series.log"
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
          proc_path: "[CURRENT_DIR]/proc"
          net_path: "[CURRENT_DIR]/proc/net"
          monitored_filesystems:
            - /data
      """

  Scenario: series returns the cpu point at the maximum
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 50,
        "load1": 1
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:01:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1060,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 70,
        "load1": 2
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:02:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1120,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 1200,
        "cpu_idle": 880,
        "cpu_iowait": 80,
        "load1": 3
      }
      """
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_percent",
        "since": "2026-12-08T06:02:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "retained_from": "2026-12-08T06:00:00+00:00",
        "since": "2026-12-08T06:02:00+00:00",
        "until": "2026-12-08T06:03:00+00:00",
        "covered": true,
        "count": 1,
        "expected": 1,
        "points": [
          {
            "at": "2026-12-08T06:02:00+00:00",
            "value": 70
          }
        ]
      }
      """

  Scenario: series returns filesystem occupation for one path
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 40
          }
        ]
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:01:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1060,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 50
          }
        ]
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:02:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1120,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 90
          }
        ]
      }
      """
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "fs_used_percent",
        "subject": "/data",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "retained_from": "2026-12-08T06:00:00+00:00",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00",
        "covered": true,
        "count": 3,
        "expected": 3,
        "points": [
          {
            "at": "2026-12-08T06:00:00+00:00",
            "value": 40
          },
          {
            "at": "2026-12-08T06:01:00+00:00",
            "value": 50
          },
          {
            "at": "2026-12-08T06:02:00+00:00",
            "value": 90
          }
        ]
      }
      """

  Scenario: A window of 300 steps is accepted
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "load1",
        "since": "2026-12-08T00:00:00+00:00",
        "until": "2026-12-08T05:00:00+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "retained_from": null,
        "since": "2026-12-08T00:00:00+00:00",
        "until": "2026-12-08T05:00:00+00:00",
        "covered": false,
        "count": 0,
        "expected": 300,
        "points": []
      }
      """

  Scenario: A window of 301 steps is refused
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "load1",
        "since": "2026-12-08T00:00:00+00:00",
        "until": "2026-12-08T05:01:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a WINDOW_TOO_WIDE
      """
      {
        "code": "WINDOW_TOO_WIDE",
        "message": "The window has more than 300 points."
      }
      """

  Scenario: A filesystem series without a subject is refused
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "fs_used_percent",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a SUBJECT_REQUIRED
      """
      {
        "code": "SUBJECT_REQUIRED",
        "message": "This metric requires a subject."
      }
      """

  Scenario: An unknown metric is refused
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_temperature",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a UNKNOWN_METRIC
      """
      {
        "code": "UNKNOWN_METRIC",
        "message": "Unknown metric."
      }
      """
