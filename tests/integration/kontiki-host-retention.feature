@kontiki_host
Feature: Drop samples older than the retention

  Scenario: A sample older than one hour is gone after the later sample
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
            filename: "[CURRENT_DIR]/kontiki-host-retention.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/host.sqlite"
        retention_hours: 1
        sample_interval_seconds: 60
        host:
          proc_path: "[CURRENT_DIR]/proc"
          net_path: "[CURRENT_DIR]/proc/net"
          monitored_filesystems: []
      """
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T04:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 100,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "load1": 9
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 200,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "load1": 1
      }
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T03:00:00+00:00",
        "until": "2026-12-08T06:01:00+00:00"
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
          "uptime_seconds": 200,
          "cpu_count": 4,
          "memory_total_bytes": 8000000000,
          "swap_total_bytes": 2000000000,
          "sampled_at": "2026-12-08T06:00:00+00:00"
        },
        "period": {
          "retained_from": "2026-12-08T06:00:00+00:00",
          "since": "2026-12-08T03:00:00+00:00",
          "until": "2026-12-08T06:01:00+00:00",
          "covered": false,
          "restarts": [],
          "load1": {
            "mean": 1,
            "min": 1,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 1,
            "max_at": "2026-12-08T06:00:00+00:00",
            "count": 1,
            "expected": 181
          }
        }
      }
      """

  Scenario: A Docker sample older than one hour is gone after the later sample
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
            filename: "[CURRENT_DIR]/kontiki-host-retention.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/host.sqlite"
        retention_hours: 1
        sample_interval_seconds: 60
        docker:
          socket: unix://[CURRENT_DIR]/docker.sock
      """
    When the Docker daemon reports the following containers
      """
      [
        {
          "id": "aabbccddeeff",
          "name": "payment",
          "state": "running",
          "health": "healthy",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa",
          "cpu_limit": 2,
          "memory_limit": 536870912,
          "exit_code": null,
          "oom": false
        }
      ]
      """
    When the host takes a Docker sample from the following reading
      """
      {
        "at": "2026-12-08T04:00:00+00:00",
        "containers": [
          {
            "id": "aabbccddeeff",
            "cpu_percent": 90,
            "memory_bytes": 900,
            "cpu_limit": 2,
            "memory_limit": 536870912
          }
        ]
      }
      """
    And the host takes a Docker sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "containers": [
          {
            "id": "aabbccddeeff",
            "cpu_percent": 10,
            "memory_bytes": 100,
            "cpu_limit": 2,
            "memory_limit": 536870912
          }
        ]
      }
      """
    When I call the RPC container_summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T03:00:00+00:00",
        "until": "2026-12-08T06:01:00+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "retained_from": "2026-12-08T06:00:00+00:00",
        "since": "2026-12-08T03:00:00+00:00",
        "until": "2026-12-08T06:01:00+00:00",
        "covered": false,
        "containers": [
          {
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa",
            "cpu_limit": 2,
            "memory_limit": 536870912,
            "cpu_percent": {
              "mean": 10,
              "min": 10,
              "min_at": "2026-12-08T06:00:00+00:00",
              "max": 10,
              "max_at": "2026-12-08T06:00:00+00:00",
              "count": 1,
              "expected": 181
            },
            "mem_bytes": {
              "mean": 100,
              "min": 100,
              "min_at": "2026-12-08T06:00:00+00:00",
              "max": 100,
              "max_at": "2026-12-08T06:00:00+00:00",
              "count": 1,
              "expected": 181
            }
          }
        ]
      }
      """
