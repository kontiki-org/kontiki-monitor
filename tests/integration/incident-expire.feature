@observer
Feature: An expired run releases the grouped follow-up

  Scenario: The deferred incident starts when the run times out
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
            filename: "[CURRENT_DIR]/observer-incident-expire.log"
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
            run_timeout_seconds: 10
            recover_interval_seconds: 1
            auto:
              on_incident: true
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
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nThe report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused.",
        "input": {
          "origin": "incident",
          "scope": {"kind": "service", "name": "payment-service"},
          "window": "1h",
          "since": "[SINCE:1h]",
          "until": "[TIMESTAMP]"
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1}
          }
        }
      }
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  |  |  |  |  | [TIMESTAMP] |
    When a "registry.instance.status_changed" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "previous_status": "active",
        "new_status": "down",
        "timestamp": "2026-07-15T12:06:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "registry:payment-service:11111111-2222-3333-4444-555555555555:state:active:down:2026-07-15T12:06:00+00:00",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "instance_state_changed",
        "severity": "critical",
        "occurred_at": "2026-07-15T12:06:00Z",
        "title": "payment-service state active → down",
        "body": "payment-service state active → down",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "previous_state": "active",
          "new_state": "down"
        },
        "expires_at": null
      }
      """
    When 12 seconds have passed
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID_2]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nThe report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered down.",
        "input": {
          "origin": "incident",
          "scope": {"kind": "service", "name": "payment-service"},
          "window": "1h",
          "since": "[SINCE:1h]",
          "until": "[TIMESTAMP]"
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1}
          }
        }
      }
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | failed | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  | EXPIRED | Run timed out. |  |  | [TIMESTAMP] |
      | [RUN_ID_2] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered down. |  |  |  |  |  | [TIMESTAMP] |
