@kontiki_host
Feature: Host readings stay off without a host block

  Scenario: summary, series and process RPCs answer HOST_DISABLED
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
            filename: "[CURRENT_DIR]/kontiki-host-readings-disabled.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/host.sqlite"
        retention_hours: 168
        sample_interval_seconds: 60
      """
    When I call the RPC summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a HOST_DISABLED
      """
      {
        "code": "HOST_DISABLED",
        "message": "Host readings are disabled."
      }
      """
    When I call the RPC series on the kontiki-host with the following arguments
      """
      {
        "metric": "load1",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a HOST_DISABLED
      """
      {
        "code": "HOST_DISABLED",
        "message": "Host readings are disabled."
      }
      """
    When I call the RPC zombie_processes on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call fails with a HOST_DISABLED
      """
      {
        "code": "HOST_DISABLED",
        "message": "Host readings are disabled."
      }
      """
    When I call the RPC process on the kontiki-host with the following arguments
      """
      {
        "pid": 1
      }
      """
    Then the kontiki-host RPC call fails with a HOST_DISABLED
      """
      {
        "code": "HOST_DISABLED",
        "message": "Host readings are disabled."
      }
      """
