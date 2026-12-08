@kontiki_host
Feature: Record the Docker events the daemon sent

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
            filename: "[CURRENT_DIR]/kontiki-host-container-events.log"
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

  Scenario: Restart keeps the id and recreate replaces it
    When the Docker daemon emits the following events
      """
      [
        {
          "at": "2026-12-08T06:00:00+00:00",
          "type": "die",
          "id": "112233445566",
          "name": "worker",
          "image": "registry.example/worker:2",
          "image_id": "sha256:bbb",
          "exit_code": 1,
          "oom": true
        },
        {
          "at": "2026-12-08T06:00:30+00:00",
          "type": "health_status",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa",
          "health": "healthy"
        },
        {
          "at": "2026-12-08T06:01:00+00:00",
          "type": "restart",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa"
        },
        {
          "at": "2026-12-08T06:01:30+00:00",
          "type": "destroy",
          "id": "112233445566",
          "name": "worker",
          "image": "registry.example/worker:2",
          "image_id": "sha256:bbb"
        },
        {
          "at": "2026-12-08T06:02:00+00:00",
          "type": "start",
          "id": "ffeeddccbbaa",
          "name": "worker",
          "image": "registry.example/worker:2",
          "image_id": "sha256:ccc"
        }
      ]
      """
    When I call the RPC container_events on the kontiki-host with the following arguments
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
        "truncated": false,
        "events": [
          {
            "at": "2026-12-08T06:00:00+00:00",
            "type": "die",
            "id": "112233445566",
            "name": "worker",
            "image": "registry.example/worker:2",
            "image_id": "sha256:bbb",
            "exit_code": 1,
            "oom": true
          },
          {
            "at": "2026-12-08T06:00:30+00:00",
            "type": "health_status",
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa",
            "health": "healthy"
          },
          {
            "at": "2026-12-08T06:01:00+00:00",
            "type": "restart",
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa"
          },
          {
            "at": "2026-12-08T06:01:30+00:00",
            "type": "destroy",
            "id": "112233445566",
            "name": "worker",
            "image": "registry.example/worker:2",
            "image_id": "sha256:bbb"
          },
          {
            "at": "2026-12-08T06:02:00+00:00",
            "type": "start",
            "id": "ffeeddccbbaa",
            "name": "worker",
            "image": "registry.example/worker:2",
            "image_id": "sha256:ccc"
          }
        ]
      }
      """
    And no "alert.normalized" event is published

  Scenario: A reconnect drops the event already stored
    When the Docker daemon emits the following events
      """
      [
        {
          "at": "2026-12-08T06:00:00+00:00",
          "type": "start",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa"
        },
        {
          "at": "2026-12-08T06:01:00+00:00",
          "type": "restart",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa"
        }
      ]
      """
    When the Docker event stream disconnects
    And the Docker daemon replays the following events
      """
      [
        {
          "at": "2026-12-08T06:01:00+00:00",
          "type": "restart",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa"
        },
        {
          "at": "2026-12-08T06:02:00+00:00",
          "type": "oom",
          "id": "aabbccddeeff",
          "name": "payment",
          "image": "registry.example/payment:1.4",
          "image_id": "sha256:aaa",
          "oom": true
        }
      ]
      """
    When I call the RPC container_events on the kontiki-host with the following arguments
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
        "truncated": false,
        "events": [
          {
            "at": "2026-12-08T06:00:00+00:00",
            "type": "start",
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa"
          },
          {
            "at": "2026-12-08T06:01:00+00:00",
            "type": "restart",
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa"
          },
          {
            "at": "2026-12-08T06:02:00+00:00",
            "type": "oom",
            "id": "aabbccddeeff",
            "name": "payment",
            "image": "registry.example/payment:1.4",
            "image_id": "sha256:aaa",
            "oom": true
          }
        ]
      }
      """

  Scenario: More than 300 events returns the 300 newest
    When the Docker daemon emits 301 die events for "112233445566" one second apart from "2026-12-08T06:00:00+00:00"
    When I call the RPC container_events on the kontiki-host with the following arguments
      """
      {
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:05:01+00:00"
      }
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "retained_from": "2026-12-08T06:00:00+00:00",
        "since": "2026-12-08T06:00:00+00:00",
        "until": "2026-12-08T06:05:01+00:00",
        "covered": true,
        "truncated": true
      }
      """
    And the response lists 300 container events
    And the oldest container event is at "2026-12-08T06:00:01+00:00"
    And the newest container event is at "2026-12-08T06:05:00+00:00"
