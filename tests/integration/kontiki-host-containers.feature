@kontiki_host
Feature: Read container inventory and consumption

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
            filename: "[CURRENT_DIR]/kontiki-host-containers.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/host.sqlite"
        retention_hours: 168
        sample_interval_seconds: 60
        docker:
          socket: unix://[CURRENT_DIR]/docker.sock
      """

  Scenario: No container is an empty inventory
    When I call the RPC containers on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "sampled_at": null,
        "containers": []
      }
      """

  Scenario: Inventory before the first sample has no consumption
    When the Docker daemon reports the following containers
      """
      [
        {
          "id": "112233445566",
          "name": "worker",
          "state": "exited",
          "health": null,
          "image": "registry.example/worker:2",
          "image_id": "sha256:bbb",
          "cpu_limit": 1,
          "memory_limit": 268435456,
          "exit_code": 1,
          "oom": true
        },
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
    When I call the RPC containers on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "sampled_at": null,
        "containers": [
          {
            "id": "112233445566",
            "name": "worker",
            "state": "exited",
            "health": null,
            "image": "registry.example/worker:2",
            "image_id": "sha256:bbb",
            "cpu_limit": 1,
            "memory_limit": 268435456,
            "exit_code": 1,
            "oom": true,
            "cpu_percent": null,
            "memory_bytes": null
          },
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
            "oom": false,
            "cpu_percent": null,
            "memory_bytes": null
          }
        ]
      }
      """

  Scenario: Three samples fill the inventory, the summary, and one series
    When the Docker daemon reports the following containers
      """
      [
        {
          "id": "112233445566",
          "name": "worker",
          "state": "exited",
          "health": null,
          "image": "registry.example/worker:2",
          "image_id": "sha256:bbb",
          "cpu_limit": 1,
          "memory_limit": 268435456,
          "exit_code": 1,
          "oom": true
        },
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
    And the host takes a Docker sample from the following reading
      """
      {
        "at": "2026-12-08T06:01:00+00:00",
        "containers": [
          {
            "id": "aabbccddeeff",
            "cpu_percent": 30,
            "memory_bytes": 200,
            "cpu_limit": 2,
            "memory_limit": 536870912
          }
        ]
      }
      """
    And the host takes a Docker sample from the following reading
      """
      {
        "at": "2026-12-08T06:02:00+00:00",
        "containers": [
          {
            "id": "aabbccddeeff",
            "cpu_percent": 50,
            "memory_bytes": 300,
            "cpu_limit": 2,
            "memory_limit": 536870912
          }
        ]
      }
      """
    When I call the RPC containers on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "sampled_at": "2026-12-08T06:02:00+00:00",
        "containers": [
          {
            "id": "112233445566",
            "name": "worker",
            "state": "exited",
            "health": null,
            "image": "registry.example/worker:2",
            "image_id": "sha256:bbb",
            "cpu_limit": 1,
            "memory_limit": 268435456,
            "exit_code": 1,
            "oom": true,
            "cpu_percent": null,
            "memory_bytes": null
          },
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
            "oom": false,
            "cpu_percent": 50,
            "memory_bytes": 300
          }
        ]
      }
      """
    When I call the RPC container_summary on the kontiki-host with the following arguments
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
        "retained_from": "2026-12-08T06:00:00+00:00",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:03:00+00:00",
        "covered": true,
        "containers": [
          {
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa",
            "cpu_limit": 2,
            "memory_limit": 536870912,
            "cpu_percent": {
              "mean": 30,
              "min": 10,
              "min_at": "2026-12-08T06:00:00+00:00",
              "max": 50,
              "max_at": "2026-12-08T06:02:00+00:00",
              "count": 3,
              "expected": 3
            },
            "mem_bytes": {
              "mean": 200,
              "min": 100,
              "min_at": "2026-12-08T06:00:00+00:00",
              "max": 300,
              "max_at": "2026-12-08T06:02:00+00:00",
              "count": 3,
              "expected": 3
            }
          }
        ]
      }
      """
    When I call the RPC container_series on the kontiki-host with the following arguments
      """
      {
        "metric": "mem_bytes",
        "subject": "aabbccddeeff",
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
            "value": 300
          }
        ]
      }
      """

  Scenario: A window of 300 steps is accepted
    When I call the RPC container_series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_percent",
        "subject": "aabbccddeeff",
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
    When I call the RPC container_series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_percent",
        "subject": "aabbccddeeff",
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

  Scenario: A container series without an id is refused
    When I call the RPC container_series on the kontiki-host with the following arguments
      """
      {
        "metric": "cpu_percent",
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

  Scenario: An unreachable Docker daemon refuses the inventory
    When the Docker daemon is unreachable
    When I call the RPC containers on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call fails with a DOCKER_UNAVAILABLE
      """
      {
        "code": "DOCKER_UNAVAILABLE",
        "message": "Docker is unreachable."
      }
      """
