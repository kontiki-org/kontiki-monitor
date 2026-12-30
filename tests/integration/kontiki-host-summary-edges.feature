@kontiki_host
Feature: Read a stored zero, a negative delta, a boot, and a short series

  Scenario: A counter that does not move is a stored zero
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
            filename: "[CURRENT_DIR]/kontiki-host-summary-edges.log"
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ]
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
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_errors": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_rx_drops": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_drops": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ]
        }
      }
      """

  Scenario: A negative counter delta is ignored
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
            filename: "[CURRENT_DIR]/kontiki-host-summary-edges.log"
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 10,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 15,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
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
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 4,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ]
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
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 5,
                "max": 5,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 1,
                "expected": 3
              },
              "net_tx_errors": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_rx_drops": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_drops": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ]
        }
      }
      """

  Scenario: A boot id change is a restart and breaks the cpu delta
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
            filename: "[CURRENT_DIR]/kontiki-host-summary-edges.log"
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
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 5000,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 0
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:01:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 5060,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 0
      }
      """
    And the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:02:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-b",
        "uptime_seconds": 10,
        "cpu_count": 4,
        "memory_total_bytes": 8000000000,
        "swap_total_bytes": 2000000000,
        "cpu_total": 20,
        "cpu_idle": 10,
        "cpu_iowait": 0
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
          "boot_id": "boot-b",
          "uptime_seconds": 10,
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
          "restarts": [
            {
              "boot_id": "boot-b",
              "at": "2026-12-08T06:02:00+00:00"
            }
          ],
          "cpu_percent": {
            "mean": 50,
            "min": 50,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 50,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 1,
            "expected": 3
          },
          "cpu_iowait_percent": {
            "mean": 0,
            "min": 0,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 0,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 1,
            "expected": 3
          }
        }
      }
      """

  Scenario: One filesystem misses a sample and the other does not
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
            filename: "[CURRENT_DIR]/kontiki-host-summary-edges.log"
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
            - /var
      """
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
          },
          {
            "path": "/var",
            "used_percent": 10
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
          },
          {
            "path": "/var",
            "used_percent": 30
          }
        ]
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
          "filesystems": [
            {
              "path": "/data",
              "fs_used_percent": {
                "mean": 60,
                "min": 40,
                "min_at": "2026-12-08T06:00:00+00:00",
                "max": 90,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 3,
                "expected": 3
              }
            },
            {
              "path": "/var",
              "fs_used_percent": {
                "mean": 20,
                "min": 10,
                "min_at": "2026-12-08T06:00:00+00:00",
                "max": 30,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ]
        }
      }
      """
