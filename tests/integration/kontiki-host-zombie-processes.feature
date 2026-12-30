@kontiki_host
Feature: List zombie processes grouped by parent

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
            filename: "[CURRENT_DIR]/kontiki-host-zombie-processes.log"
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

  Scenario: No zombie leaves an empty group list
    When the following processes are present on the host
      """
      [
        {
          "pid": 1,
          "ppid": 0,
          "name": "systemd",
          "state": "S",
          "cmdline": "/sbin/init",
          "nspid": [1]
        },
        {
          "pid": 200,
          "ppid": 1,
          "name": "python",
          "state": "S",
          "cmdline": "python worker.py",
          "nspid": [200, 1]
        }
      ]
      """
    When I call the RPC zombie_processes on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "groups": []
      }
      """

  Scenario: Zombies are grouped by parent and executable name
    When the following processes are present on the host
      """
      [
        {
          "pid": 1,
          "ppid": 0,
          "name": "systemd",
          "state": "S",
          "cmdline": "/sbin/init",
          "nspid": [1]
        },
        {
          "pid": 4200,
          "ppid": 1,
          "name": "python",
          "state": "S",
          "cmdline": "python worker.py",
          "nspid": [4200, 1]
        },
        {
          "pid": 4201,
          "ppid": 4200,
          "name": "sh",
          "state": "Z",
          "cmdline": "",
          "nspid": [4201, 7]
        },
        {
          "pid": 4202,
          "ppid": 4200,
          "name": "sh",
          "state": "Z",
          "cmdline": "",
          "nspid": [4202, 8]
        },
        {
          "pid": 4203,
          "ppid": 4200,
          "name": "sleep",
          "state": "Z",
          "cmdline": "",
          "nspid": [4203, 9]
        },
        {
          "pid": 5100,
          "ppid": 1,
          "name": "containerd-shim",
          "state": "S",
          "cmdline": "containerd-shim -namespace moby -id pay",
          "nspid": [5100]
        },
        {
          "pid": 5101,
          "ppid": 5100,
          "name": "sh",
          "state": "Z",
          "cmdline": "",
          "nspid": [5101, 1]
        }
      ]
      """
    When I call the RPC zombie_processes on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "groups": [
          {
            "ppid": 4200,
            "name": "sh",
            "count": 2,
            "parent": {
              "pid": 4200,
              "ppid": 1,
              "name": "python",
              "cmdline": "python worker.py",
              "nspid": 1
            }
          },
          {
            "ppid": 4200,
            "name": "sleep",
            "count": 1,
            "parent": {
              "pid": 4200,
              "ppid": 1,
              "name": "python",
              "cmdline": "python worker.py",
              "nspid": 1
            }
          },
          {
            "ppid": 5100,
            "name": "sh",
            "count": 1,
            "parent": {
              "pid": 5100,
              "ppid": 1,
              "name": "containerd-shim",
              "cmdline": "containerd-shim -namespace moby -id pay",
              "nspid": 5100
            }
          }
        ]
      }
      """

  Scenario: A missing parent leaves parent null
    When the following processes are present on the host
      """
      [
        {
          "pid": 1,
          "ppid": 0,
          "name": "systemd",
          "state": "S",
          "cmdline": "/sbin/init",
          "nspid": [1]
        },
        {
          "pid": 9001,
          "ppid": 8999,
          "name": "sh",
          "state": "Z",
          "cmdline": "",
          "nspid": [9001]
        }
      ]
      """
    When I call the RPC zombie_processes on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "groups": [
          {
            "ppid": 8999,
            "name": "sh",
            "count": 1,
            "parent": null
          }
        ]
      }
      """
