@kontiki_host
Feature: Read one host process by PID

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
            filename: "[CURRENT_DIR]/kontiki-host-process-info.log"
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

  Scenario: A process returns its parent, name, command and namespace PID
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
        }
      ]
      """
    When I call the RPC process on the kontiki-host with the following arguments
      """
      {
        "pid": 4200
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "pid": 4200,
        "ppid": 1,
        "name": "python",
        "cmdline": "python worker.py",
        "nspid": 1
      }
      """

  Scenario: A host process keeps the same PID in its namespace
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
        }
      ]
      """
    When I call the RPC process on the kontiki-host with the following arguments
      """
      {
        "pid": 1
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "pid": 1,
        "ppid": 0,
        "name": "systemd",
        "cmdline": "/sbin/init",
        "nspid": 1
      }
      """

  Scenario: An unknown PID is refused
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
        }
      ]
      """
    When I call the RPC process on the kontiki-host with the following arguments
      """
      {
        "pid": 99999
      }
      """
    Then the kontiki-host RPC call fails with a PROCESS_NOT_FOUND
      """
      {
        "code": "PROCESS_NOT_FOUND",
        "message": "Process not found."
      }
      """
