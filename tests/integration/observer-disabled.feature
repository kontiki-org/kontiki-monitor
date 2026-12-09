@observer
Feature: Investigation without an observer block

  Background:
    Given the kontiki-monitor is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        http:
          disable: true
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
            filename: "[CURRENT_DIR]/observer-disabled.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        monitor:
          poll_interval_seconds: 3600
      """

  Scenario: Log readings are disabled
    When I call the RPC log on the kontiki-monitor with the following arguments
      """
      {
        "_id": "f-1"
      }
      """
    Then the kontiki-monitor RPC call fails with a LOGS_DISABLED
      """
      {
        "code": "LOGS_DISABLED",
        "message": "Logs are disabled."
      }
      """
    When I call the RPC logs on the kontiki-monitor with the following arguments
      """
      {
        "scope": {"kind": "system"},
        "since": "2026-12-04T06:00:00+00:00",
        "until": "2026-12-04T07:00:00+00:00"
      }
      """
    Then the kontiki-monitor RPC call fails with a LOGS_DISABLED
      """
      {
        "code": "LOGS_DISABLED",
        "message": "Logs are disabled."
      }
      """

  Scenario: Analysis RPCs are disabled
    When I call the RPC analyze on the kontiki-monitor with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "instructions": "Read the mesh."
      }
      """
    Then the kontiki-monitor RPC call fails with a ANALYSIS_DISABLED
      """
      {
        "code": "ANALYSIS_DISABLED",
        "message": "Analysis is disabled."
      }
      """
    Then the kontiki-monitor does not publish an ai.run.requested event
    When I call the RPC refine on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "missing",
        "instructions": "Check the gap on catalog."
      }
      """
    Then the kontiki-monitor RPC call fails with a ANALYSIS_DISABLED
      """
      {
        "code": "ANALYSIS_DISABLED",
        "message": "Analysis is disabled."
      }
      """
    When I call the RPC list_reports on the kontiki-monitor with the following arguments
      """
      {}
      """
    Then the kontiki-monitor RPC call fails with a ANALYSIS_DISABLED
      """
      {
        "code": "ANALYSIS_DISABLED",
        "message": "Analysis is disabled."
      }
      """
    When I call the RPC get_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "missing"
      }
      """
    Then the kontiki-monitor RPC call fails with a ANALYSIS_DISABLED
      """
      {
        "code": "ANALYSIS_DISABLED",
        "message": "Analysis is disabled."
      }
      """
    When I call the RPC delete_report on the kontiki-monitor with the following arguments
      """
      {
        "run_id": "missing"
      }
      """
    Then the kontiki-monitor RPC call fails with a ANALYSIS_DISABLED
      """
      {
        "code": "ANALYSIS_DISABLED",
        "message": "Analysis is disabled."
      }
      """
