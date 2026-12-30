@kontiki_host
Feature: Summarise host measurements over a period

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
            filename: "[CURRENT_DIR]/kontiki-host-summary.log"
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

  Scenario: Three samples become current state and period aggregates
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 50,
        "load1": 1,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 6000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 2000000000,
        "swap_in_pages": 0,
        "swap_out_pages": 0,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 40
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 0,
        "tcp_resets": 0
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
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 70,
        "load1": 2,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 4000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 1000000000,
        "swap_in_pages": 10,
        "swap_out_pages": 4,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 50
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 1000,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 2,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 3,
        "tcp_resets": 0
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
        "cpu_total": 1200,
        "cpu_idle": 880,
        "cpu_iowait": 80,
        "load1": 3,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 2000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 0,
        "swap_in_pages": 10,
        "swap_out_pages": 12,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 90
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 5000,
            "write_bytes": 200
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 5,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 4
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 4,
        "tcp_resets": 2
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
          "cpu_percent": {
            "mean": 60,
            "min": 50,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 70,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
          "load1": {
            "mean": 2,
            "min": 1,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 3,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "cpu_iowait_percent": {
            "mean": 15,
            "min": 10,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 20,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "mem_available_bytes": {
            "mean": 4000000000,
            "min": 2000000000,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 6000000000,
            "max_at": "2026-12-08T06:00:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_used_bytes": {
            "mean": 1000000000,
            "min": 0,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 2000000000,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_in_pages": {
            "total": 10,
            "max": 10,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "swap_out_pages": {
            "total": 12,
            "max": 8,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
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
            }
          ],
          "devices": [
            {
              "name": "vda",
              "disk_read_bytes": {
                "total": 5000,
                "max": 4000,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              },
              "disk_write_bytes": {
                "total": 200,
                "max": 200,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 5,
                "max": 3,
                "max_at": "2026-12-08T06:02:00+00:00",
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
                "total": 1,
                "max": 1,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_drops": {
                "total": 4,
                "max": 4,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "tcp_retransmissions": {
            "total": 4,
            "max": 3,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "tcp_resets": {
            "total": 2,
            "max": 2,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          }
        }
      }
      """

  Scenario: A since before retained_from is not covered
    The aggregates still describe the samples that fall inside the window.
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 50,
        "load1": 1,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 6000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 2000000000,
        "swap_in_pages": 0,
        "swap_out_pages": 0,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 40
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 0,
        "tcp_resets": 0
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
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 70,
        "load1": 2,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 4000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 1000000000,
        "swap_in_pages": 10,
        "swap_out_pages": 4,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 50
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 1000,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 2,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 3,
        "tcp_resets": 0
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
        "cpu_total": 1200,
        "cpu_idle": 880,
        "cpu_iowait": 80,
        "load1": 3,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 2000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 0,
        "swap_in_pages": 10,
        "swap_out_pages": 12,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 90
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 5000,
            "write_bytes": 200
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 5,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 4
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 4,
        "tcp_resets": 2
      }
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T05:00:00+00:00",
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
          "since": "2026-12-08T05:00:00+00:00",
          "until": "2026-12-08T06:03:00+00:00",
          "covered": false,
          "restarts": [],
          "cpu_percent": {
            "mean": 60,
            "min": 50,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 70,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 63
          },
          "load1": {
            "mean": 2,
            "min": 1,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 3,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 63
          },
          "cpu_iowait_percent": {
            "mean": 15,
            "min": 10,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 20,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 63
          },
          "mem_available_bytes": {
            "mean": 4000000000,
            "min": 2000000000,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 6000000000,
            "max_at": "2026-12-08T06:00:00+00:00",
            "count": 3,
            "expected": 63
          },
          "swap_used_bytes": {
            "mean": 1000000000,
            "min": 0,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 2000000000,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 63
          },
          "swap_in_pages": {
            "total": 10,
            "max": 10,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 63
          },
          "swap_out_pages": {
            "total": 12,
            "max": 8,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 63
          },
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
                "expected": 63
              }
            }
          ],
          "devices": [
            {
              "name": "vda",
              "disk_read_bytes": {
                "total": 5000,
                "max": 4000,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 63
              },
              "disk_write_bytes": {
                "total": 200,
                "max": 200,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 63
              }
            }
          ],
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 5,
                "max": 3,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 63
              },
              "net_tx_errors": {
                "total": 0,
                "max": 0,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 63
              },
              "net_rx_drops": {
                "total": 1,
                "max": 1,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 63
              },
              "net_tx_drops": {
                "total": 4,
                "max": 4,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 63
              }
            }
          ],
          "tcp_retransmissions": {
            "total": 4,
            "max": 3,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 63
          },
          "tcp_resets": {
            "total": 2,
            "max": 2,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 63
          }
        }
      }
      """

  Scenario: A null since starts at retained_from
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 50,
        "load1": 1,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 6000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 2000000000,
        "swap_in_pages": 0,
        "swap_out_pages": 0,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 40
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 0,
        "tcp_resets": 0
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
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 70,
        "load1": 2,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 4000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 1000000000,
        "swap_in_pages": 10,
        "swap_out_pages": 4,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 50
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 1000,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 2,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 3,
        "tcp_resets": 0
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
        "cpu_total": 1200,
        "cpu_idle": 880,
        "cpu_iowait": 80,
        "load1": 3,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 2000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 0,
        "swap_in_pages": 10,
        "swap_out_pages": 12,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 90
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 5000,
            "write_bytes": 200
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 5,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 4
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 4,
        "tcp_resets": 2
      }
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": null,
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
          "cpu_percent": {
            "mean": 60,
            "min": 50,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 70,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
          "load1": {
            "mean": 2,
            "min": 1,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 3,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "cpu_iowait_percent": {
            "mean": 15,
            "min": 10,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 20,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "mem_available_bytes": {
            "mean": 4000000000,
            "min": 2000000000,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 6000000000,
            "max_at": "2026-12-08T06:00:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_used_bytes": {
            "mean": 1000000000,
            "min": 0,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 2000000000,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_in_pages": {
            "total": 10,
            "max": 10,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "swap_out_pages": {
            "total": 12,
            "max": 8,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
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
            }
          ],
          "devices": [
            {
              "name": "vda",
              "disk_read_bytes": {
                "total": 5000,
                "max": 4000,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              },
              "disk_write_bytes": {
                "total": 200,
                "max": 200,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 5,
                "max": 3,
                "max_at": "2026-12-08T06:02:00+00:00",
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
                "total": 1,
                "max": 1,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_drops": {
                "total": 4,
                "max": 4,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "tcp_retransmissions": {
            "total": 4,
            "max": 3,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "tcp_resets": {
            "total": 2,
            "max": 2,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          }
        }
      }
      """

  Scenario: A null until is the clock
    Given the clock is "2026-12-08T06:03:00+00:00"
    When the host takes a sample from the following reading
      """
      {
        "at": "2026-12-08T06:00:00+00:00",
        "hostname": "box-a7f2",
        "boot_id": "boot-a",
        "uptime_seconds": 1000,
        "cpu_count": 4,
        "cpu_total": 1000,
        "cpu_idle": 800,
        "cpu_iowait": 50,
        "load1": 1,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 6000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 2000000000,
        "swap_in_pages": 0,
        "swap_out_pages": 0,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 40
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 0,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 0,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 0,
        "tcp_resets": 0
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
        "cpu_total": 1100,
        "cpu_idle": 850,
        "cpu_iowait": 70,
        "load1": 2,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 4000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 1000000000,
        "swap_in_pages": 10,
        "swap_out_pages": 4,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 50
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 1000,
            "write_bytes": 0
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 2,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 0
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 3,
        "tcp_resets": 0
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
        "cpu_total": 1200,
        "cpu_idle": 880,
        "cpu_iowait": 80,
        "load1": 3,
        "memory_total_bytes": 8000000000,
        "memory_available_bytes": 2000000000,
        "swap_total_bytes": 2000000000,
        "swap_free_bytes": 0,
        "swap_in_pages": 10,
        "swap_out_pages": 12,
        "filesystems": [
          {
            "path": "/data",
            "used_percent": 90
          }
        ],
        "devices": [
          {
            "name": "vda",
            "read_bytes": 5000,
            "write_bytes": 200
          },
          {
            "name": "loop0",
            "read_bytes": 999,
            "write_bytes": 0
          },
          {
            "name": "ram0",
            "read_bytes": 0,
            "write_bytes": 0
          }
        ],
        "interfaces": [
          {
            "name": "eth0",
            "rx_errors": 5,
            "tx_errors": 0,
            "rx_drops": 1,
            "tx_drops": 4
          },
          {
            "name": "lo",
            "rx_errors": 50,
            "tx_errors": 0,
            "rx_drops": 0,
            "tx_drops": 0
          }
        ],
        "tcp_retransmissions": 4,
        "tcp_resets": 2
      }
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": null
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
          "cpu_percent": {
            "mean": 60,
            "min": 50,
            "min_at": "2026-12-08T06:01:00+00:00",
            "max": 70,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
          "load1": {
            "mean": 2,
            "min": 1,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 3,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "cpu_iowait_percent": {
            "mean": 15,
            "min": 10,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 20,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "mem_available_bytes": {
            "mean": 4000000000,
            "min": 2000000000,
            "min_at": "2026-12-08T06:02:00+00:00",
            "max": 6000000000,
            "max_at": "2026-12-08T06:00:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_used_bytes": {
            "mean": 1000000000,
            "min": 0,
            "min_at": "2026-12-08T06:00:00+00:00",
            "max": 2000000000,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 3,
            "expected": 3
          },
          "swap_in_pages": {
            "total": 10,
            "max": 10,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "swap_out_pages": {
            "total": 12,
            "max": 8,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          },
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
            }
          ],
          "devices": [
            {
              "name": "vda",
              "disk_read_bytes": {
                "total": 5000,
                "max": 4000,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              },
              "disk_write_bytes": {
                "total": 200,
                "max": 200,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "interfaces": [
            {
              "name": "eth0",
              "net_rx_errors": {
                "total": 5,
                "max": 3,
                "max_at": "2026-12-08T06:02:00+00:00",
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
                "total": 1,
                "max": 1,
                "max_at": "2026-12-08T06:01:00+00:00",
                "count": 2,
                "expected": 3
              },
              "net_tx_drops": {
                "total": 4,
                "max": 4,
                "max_at": "2026-12-08T06:02:00+00:00",
                "count": 2,
                "expected": 3
              }
            }
          ],
          "tcp_retransmissions": {
            "total": 4,
            "max": 3,
            "max_at": "2026-12-08T06:01:00+00:00",
            "count": 2,
            "expected": 3
          },
          "tcp_resets": {
            "total": 2,
            "max": 2,
            "max_at": "2026-12-08T06:02:00+00:00",
            "count": 2,
            "expected": 3
          }
        }
      }
      """

  Scenario: No sample leaves the period uncovered and the filesystem unobserved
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
          "boot_id": null,
          "uptime_seconds": null,
          "cpu_count": null,
          "memory_total_bytes": null,
          "swap_total_bytes": null,
          "sampled_at": null
        },
        "period": {
          "retained_from": null,
          "since": "2026-12-08T06:00:00+00:00",
          "until": "2026-12-08T06:03:00+00:00",
          "covered": false,
          "restarts": [],
          "filesystems": [
            {
              "path": "/data",
              "fs_used_percent": {
                "count": 0,
                "expected": 3
              }
            }
          ]
        }
      }
      """

  Scenario: A naive timestamp is refused
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a NAIVE_TIMESTAMP
      """
      {
        "code": "NAIVE_TIMESTAMP",
        "message": "Timestamp must include a timezone."
      }
      """
