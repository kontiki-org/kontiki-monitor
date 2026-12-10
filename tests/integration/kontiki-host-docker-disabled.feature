@kontiki_host
Feature: Docker stays off without a docker block

  Scenario: The five Docker RPCs answer DOCKER_DISABLED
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
            filename: "[CURRENT_DIR]/kontiki-host-docker-disabled.log"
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
    When I call the RPC containers on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call fails with a DOCKER_DISABLED
      """
      {
        "code": "DOCKER_DISABLED",
        "message": "Docker is disabled."
      }
      """
    When I call the RPC container_summary on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a DOCKER_DISABLED
      """
      {
        "code": "DOCKER_DISABLED",
        "message": "Docker is disabled."
      }
      """
    When I call the RPC container_series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_percent",
        "subject": "aabbccddeeff",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a DOCKER_DISABLED
      """
      {
        "code": "DOCKER_DISABLED",
        "message": "Docker is disabled."
      }
      """
    When I call the RPC container_events on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00"
      }
      """
    Then the kontiki-host RPC call fails with a DOCKER_DISABLED
      """
      {
        "code": "DOCKER_DISABLED",
        "message": "Docker is disabled."
      }
      """
    When I call the RPC container_inspect on the kontiki-host with the following arguments
      """
      {
        "container_id": "aabbccddeeff"
      }
      """
    Then the kontiki-host RPC call fails with a DOCKER_DISABLED
      """
      {
        "code": "DOCKER_DISABLED",
        "message": "Docker is disabled."
      }
      """
