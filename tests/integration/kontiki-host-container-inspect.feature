@kontiki_host
Feature: Inspect one container deployment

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
            filename: "[CURRENT_DIR]/kontiki-host-container-inspect.log"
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

  Scenario: Inspect returns the selective deployment fields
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
          "oom": false,
          "entrypoint": ["/usr/bin/python", "-m", "payment"],
          "cmd": ["serve", "--token", "secret-value"],
          "healthcheck": {
            "test": ["CMD", "curl", "-f", "http://127.0.0.1:8080/health"],
            "interval_seconds": 30,
            "timeout_seconds": 5,
            "retries": 3,
            "start_period_seconds": 10
          },
          "mounts": [
            {
              "type": "bind",
              "source": "/data/payment",
              "destination": "/var/lib/payment",
              "read_only": false
            },
            {
              "type": "volume",
              "source": "payment-config",
              "destination": "/etc/payment",
              "read_only": true
            }
          ],
          "network_mode": "bridge",
          "pid_mode": "",
          "init": true,
          "restart_policy": {
            "name": "unless-stopped",
            "maximum_retry_count": 0
          }
        }
      ]
      """
    When I call the RPC container_inspect on the kontiki-host with the following arguments
      """
      {
        "container_id": "aabbccddeeff"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "id": "aabbccddeeff",
        "name": "payment",
        "image": "registry.example/payment:1.4",
        "image_id": "sha256:aaa",
        "entrypoint": ["/usr/bin/python"],
        "cmd": ["serve"],
        "healthcheck": {
          "test": ["CMD", "curl", "-f", "http://127.0.0.1:8080/health"],
          "interval_seconds": 30,
          "timeout_seconds": 5,
          "retries": 3,
          "start_period_seconds": 10
        },
        "mounts": [
          {
            "type": "bind",
            "source": "/data/payment",
            "destination": "/var/lib/payment",
            "read_only": false
          },
          {
            "type": "volume",
            "source": "payment-config",
            "destination": "/etc/payment",
            "read_only": true
          }
        ],
        "network_mode": "bridge",
        "pid_mode": "",
        "init": true,
        "cpu_limit": 2,
        "memory_limit": 536870912,
        "restart_policy": {
          "name": "unless-stopped",
          "maximum_retry_count": 0
        }
      }
      """

  Scenario: Missing optional deployment fields are null or empty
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
          "cpu_limit": null,
          "memory_limit": null,
          "exit_code": 1,
          "oom": true,
          "entrypoint": null,
          "cmd": null,
          "healthcheck": null,
          "mounts": [],
          "network_mode": "host",
          "pid_mode": "host",
          "init": false,
          "restart_policy": {
            "name": "no",
            "maximum_retry_count": 0
          }
        }
      ]
      """
    When I call the RPC container_inspect on the kontiki-host with the following arguments
      """
      {
        "container_id": "112233445566"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "id": "112233445566",
        "name": "worker",
        "image": "registry.example/worker:2",
        "image_id": "sha256:bbb",
        "entrypoint": null,
        "cmd": null,
        "healthcheck": null,
        "mounts": [],
        "network_mode": "host",
        "pid_mode": "host",
        "init": false,
        "cpu_limit": null,
        "memory_limit": null,
        "restart_policy": {
          "name": "no",
          "maximum_retry_count": 0
        }
      }
      """

  Scenario: An unknown container is refused
    When the Docker daemon reports the following containers
      """
      []
      """
    When I call the RPC container_inspect on the kontiki-host with the following arguments
      """
      {
        "container_id": "missing000001"
      }
      """
    Then the kontiki-host RPC call fails with a CONTAINER_NOT_FOUND
      """
      {
        "code": "CONTAINER_NOT_FOUND",
        "message": "Container not found."
      }
      """
