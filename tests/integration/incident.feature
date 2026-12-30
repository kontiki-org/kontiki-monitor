@observer
Feature: An incident starts a reading

  Background:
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
            filename: "[CURRENT_DIR]/observer-incident.log"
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
              on_incident: true
      """

  Scenario: A new exception fingerprint starts a reading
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

  Scenario: The same fingerprint does not start another reading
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
    When a "registry.exception.recorded" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "99999999-8888-7777-6666-555555555555",
        "exception_type": "RuntimeError",
        "message": "SMTP connection refused",
        "timestamp": "2026-07-15T12:03:00Z"
      }
      """
    Then no "alert.normalized" event is published
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  |  |  |  |  | [TIMESTAMP] |

  Scenario: A silenced service does not start a reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When I call the RPC add_silence on the kontiki-monitor with the following arguments
      """
      {
        "service_name": "payment-service"
      }
      """
    Then the kontiki-monitor RPC call succeeds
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
    Then no "alert.normalized" event is published
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: Entering degraded starts a reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When a "registry.instance.status_changed" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "previous_status": "active",
        "new_status": "degraded",
        "reason": "demo degrade requested",
        "timestamp": "2026-07-15T12:00:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "registry:payment-service:11111111-2222-3333-4444-555555555555:state:active:degraded:2026-07-15T12:00:00+00:00",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "instance_state_changed",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:00:00Z",
        "title": "payment-service state active → degraded",
        "body": "payment-service state active → degraded",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "previous_state": "active",
          "new_state": "degraded",
          "reason": "demo degrade requested"
        },
        "expires_at": null
      }
      """
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nThe report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered degraded: demo degrade requested.",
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
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered degraded: demo degrade requested. |  |  |  |  |  | [TIMESTAMP] |

  Scenario: Entering down starts a reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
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
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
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
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered down. |  |  |  |  |  | [TIMESTAMP] |

  Scenario: Returning to active does not start a reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When a "registry.instance.status_changed" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "previous_status": "degraded",
        "new_status": "active",
        "timestamp": "2026-07-15T12:05:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "registry:payment-service:11111111-2222-3333-4444-555555555555:state:degraded:active:2026-07-15T12:05:00+00:00",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "instance_state_changed",
        "severity": "low",
        "occurred_at": "2026-07-15T12:05:00Z",
        "title": "payment-service state degraded → active",
        "body": "payment-service state degraded → active",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "previous_state": "degraded",
          "new_state": "active"
        },
        "expires_at": null
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |


  Scenario: An exception on kontiki-monitor does not start a reading
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When a "registry.exception.recorded" event is published with payload
      """
      {
        "service_name": "kontiki-monitor",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "exception_type": "RuntimeError",
        "message": "investigation failed",
        "timestamp": "2026-07-15T12:02:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "exception:kontiki-monitor:3e18efc73841",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "exception_recorded",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:02:00Z",
        "title": "kontiki-monitor RuntimeError",
        "body": "investigation failed",
        "areas": [],
        "attributes": {
          "service_name": "kontiki-monitor",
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


  Scenario: Incidents during a run are grouped into one follow-up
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
        "new_status": "degraded",
        "reason": "demo degrade requested",
        "timestamp": "2026-07-15T12:00:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "registry:payment-service:11111111-2222-3333-4444-555555555555:state:active:degraded:2026-07-15T12:00:00+00:00",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "instance_state_changed",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:00:00Z",
        "title": "payment-service state active → degraded",
        "body": "payment-service state active → degraded",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "previous_state": "active",
          "new_state": "degraded",
          "reason": "demo degrade requested"
        },
        "expires_at": null
      }
      """
    When a "registry.exception.recorded" event is published with payload
      """
      {
        "service_name": "payment-service",
        "instance_id": "11111111-2222-3333-4444-555555555555",
        "exception_type": "TimeoutError",
        "message": "upstream timed out",
        "timestamp": "2026-07-15T12:04:00Z"
      }
      """
    Then an "alert.normalized" event is published with payload
      """
      {
        "schema_version": "1.0",
        "alert_id": "exception:payment-service:da8c08699ebc",
        "source": "kontiki-monitor",
        "category": "kontiki.registry",
        "event_type": "exception_recorded",
        "severity": "severe",
        "occurred_at": "2026-07-15T12:04:00Z",
        "title": "payment-service TimeoutError",
        "body": "upstream timed out",
        "areas": [],
        "attributes": {
          "service_name": "payment-service",
          "instance_id": "11111111-2222-3333-4444-555555555555",
          "exception_type": "TimeoutError",
          "resolution": "open"
        },
        "expires_at": null
      }
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  |  |  |  |  | [TIMESTAMP] |
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Nothing to report."
        }
      }
      """
    Then the kontiki-monitor publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID_2]",
        "profile": "ops",
        "instructions": "The synthesis is Markdown.\nIt answers the mission.\nIt is written in the language of the mission.\nIt relies on the tools and the input.\n\nThe report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered degraded: demo degrade requested. payment-service recorded TimeoutError: upstream timed out.",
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
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | ready | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. | Nothing to report. |  |  |  |  | [TIMESTAMP] |
      | [RUN_ID_2] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered degraded: demo degrade requested. payment-service recorded TimeoutError: upstream timed out. |  |  |  |  |  | [TIMESTAMP] |

  Scenario: A failed run releases the grouped follow-up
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
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  |  |  |  |  | [TIMESTAMP] |
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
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
      | [RUN_ID] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | failed | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service recorded RuntimeError: SMTP connection refused. |  | MAX_RUN_SECONDS | Run time limit exceeded: 180s |  |  | [TIMESTAMP] |
      | [RUN_ID_2] | incident | service | payment-service | 1h | [SINCE:1h] | [TIMESTAMP] | pending | The report adds what the alert does not say. Keep it concise. Report only findings that help explain the incident, its context or its consequences. Distinguish facts from hypotheses. Omit irrelevant metrics and redundant information. The window bounds events, logs, and flows. Live readings stay open. payment-service entered down. |  |  |  |  |  | [TIMESTAMP] |
