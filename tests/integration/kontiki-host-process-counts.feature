@kontiki_host
Feature: Historize process and zombie counts on each host sample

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
            filename: "[CURRENT_DIR]/kontiki-host-process-counts.log"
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
          monitored_filesystems: []
      """

  Scenario: Process and zombie counts become period gauges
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
        "process_count": 120,
        "zombie_count": 0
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
        "process_count": 135,
        "zombie_count": 3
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
        "process_count": 150,
        "zombie_count": 9
      }
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "current": {
          "service_name": "edge-1",
          "hostname": "box-a7f2",
          "boot_id": "boot-a",
          "uptime_seconds": 1120,
          "cpu_count": 4,
          "memory_total_bytes": 8000000000,
          "swap_total_bytes": 2000000000,
          "sampled_at": "2026-12-08T06:02:00+00:00"
        },
        "period": {
          "retained_from": "2026-12-08T06:00:00+00:00",
          "since": "2026-12-08T06:00:00+00:00",
          "until": "2026-12-08T06:03:00+00:00",
          "covered": true,
          "restarts": [],
          "process_count": {
            "mean": 135,
            "min": 120,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 150,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "zombie_count": {
            "mean": 4,
            "min": 0,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 9,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          }
        }
      }
      """

  Scenario: series returns process_count points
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
        "process_count": 120,
        "zombie_count": 0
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
        "process_count": 135,
        "zombie_count": 3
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
        "process_count": 150,
        "zombie_count": 9
      }
      """
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "process_count",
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
            "value": 120
          },
          {
            "at": "2026-12-08T06:01:00+00:00",
            "value": 135
          },
          {
            "at": "2026-12-08T06:02:00+00:00",
            "value": 150
          }
        ]
      }
      """

  Scenario: series returns zombie_count points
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
        "process_count": 120,
        "zombie_count": 0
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
        "process_count": 135,
        "zombie_count": 3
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
        "process_count": 150,
        "zombie_count": 9
      }
      """
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "zombie_count",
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
            "value": 0
          },
          {
            "at": "2026-12-08T06:01:00+00:00",
            "value": 3
          },
          {
            "at": "2026-12-08T06:02:00+00:00",
            "value": 9
          }
        ]
      }
      """
