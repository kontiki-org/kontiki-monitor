@observer
Feature: An incident reading stays off unless on_incident is set

  Scenario: An exception does not start a reading when on_incident is false
    Given the kontiki-monitor is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        registration:
          disable: true
        peers:
          ai: kontiki-ai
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
            filename: "[CURRENT_DIR]/observer-incident-off.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        monitor:
          category: "kontiki.registry"
          poll_interval_seconds: 3600
        observer:
          analysis:
            sqlite_path: "[CURRENT_DIR]/observer.sqlite"
            ai_profile: ops
            run_timeout_seconds: 900
            recover_interval_seconds: 3600
            auto:
              on_incident: false
      """
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When a "registry.exception.recorded" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "exception_type": "RuntimeError",
        "message": "SMTP connection refused",
        "timestamp": "2026-07-15T12:02:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "exception:payment-service:f406e9080e69",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "exception_recorded",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:02:00Z",
        "title": "payment-service RuntimeError",
        "body": "SMTP connection refused",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "exception_type": "RuntimeError",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: An exception does not start a reading without an auto block
    Given the kontiki-monitor is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        registration:
          disable: true
        peers:
          ai: kontiki-ai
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
            filename: "[CURRENT_DIR]/observer-incident-off.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        monitor:
          category: "kontiki.registry"
          poll_interval_seconds: 3600
        observer:
          analysis:
            sqlite_path: "[CURRENT_DIR]/observer.sqlite"
            ai_profile: ops
            run_timeout_seconds: 900
            recover_interval_seconds: 3600
      """
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When a "registry.exception.recorded" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "exception_type": "RuntimeError",
        "message": "SMTP connection refused",
        "timestamp": "2026-07-15T12:02:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "exception:payment-service:f406e9080e69",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "exception_recorded",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:02:00Z",
        "title": "payment-service RuntimeError",
        "body": "SMTP connection refused",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "exception_type": "RuntimeError",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
