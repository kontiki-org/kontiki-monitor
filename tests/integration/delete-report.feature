@observer
Feature: Delete one finished report from the journal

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
            filename: "[CURRENT_DIR]/observer-delete-report.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        monitor:
          poll_interval_seconds: 3600
        observer:
          analysis:
            sqlite_path: "[CURRENT_DIR]/observer.sqlite"
            ai_profile: ops
            run_timeout_seconds: 900
            recover_interval_seconds: 3600
      """

  Scenario: A ready report is removed
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt         | synthesis          | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh. | Nothing to report. |      |         | 12     |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1"
      }
      """
    Then the kontiki-monitor RPC call succeeds
    And the kontiki-monitor RPC response is
      """
      {}
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: A failed report is removed
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt         | synthesis | code    | message          | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | failed | Read the mesh. |           | EXPIRED | Run timed out.   |        |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1"
      }
      """
    Then the kontiki-monitor RPC call succeeds
    And the kontiki-monitor RPC response is
      """
      {}
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: Deleting a parent leaves the refine child
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt                    | synthesis                              | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Read the mesh.            | Nothing to report.                     |      |         | 12     |           | 2026-12-04T15:00:00+00:00 |
      | child-1  | refine | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Check the gap on catalog. | The catalog gap is a publishing delay. |      |         | 8      | parent-1  | 2026-12-04T15:05:00+00:00 |
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1"
      }
      """
    Then the kontiki-monitor RPC call succeeds
    And the kontiki-monitor RPC response is
      """
      {}
      """
    Then the journal contains
      | id      | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status | prompt                    | synthesis                              | code | message | tokens | parent_id | created_at                |
      | child-1 | refine | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | ready  | Check the gap on catalog. | The catalog gap is a publishing delay. |      |         | 8      | parent-1  | 2026-12-04T15:05:00+00:00 |

  Scenario: An unknown report is refused
    Given the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "missing"
      }
      """
    Then the kontiki-monitor RPC call fails with a REPORT_NOT_FOUND
      """
      {
        "code": "REPORT_NOT_FOUND",
        "message": "Report not found."
      }
      """
    Then the journal contains
      | id | origin | scope_kind | scope_name | window | since_at | until_at | status | prompt | synthesis | code | message | tokens | parent_id | created_at |

  Scenario: A pending report is refused
    Given the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status  | prompt         | synthesis | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | pending | Read the mesh. |           |      |         |        |           | 2026-12-04T15:00:00+00:00 |
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "parent-1"
      }
      """
    Then the kontiki-monitor RPC call fails with a REPORT_NOT_READY
      """
      {
        "code": "REPORT_NOT_READY",
        "message": "Report is not ready."
      }
      """
    Then the journal contains
      | id       | origin | scope_kind | scope_name | window | since_at                  | until_at                  | status  | prompt         | synthesis | code | message | tokens | parent_id | created_at                |
      | parent-1 | manual | group      | earth      | 24h    | 2026-12-03T15:00:00+00:00 | 2026-12-04T15:00:00+00:00 | pending | Read the mesh. |           |      |         |        |           | 2026-12-04T15:00:00+00:00 |
