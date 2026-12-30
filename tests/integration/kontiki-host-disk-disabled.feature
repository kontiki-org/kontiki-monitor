@kontiki_host
Feature: Disk alerts stay off without an alerting.disk block

  @disk
  Scenario: A full filesystem publishes no disk alert when alerting.disk is omitted
    Given the kontiki-host is running with the following configuration
      """
      kontiki:
        service_name: edge-1
        amqp:
          url: amqp://guest:guest@localhost/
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
            filename: /tmp/kontiki-host.log
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: /tmp/kontiki-host.sqlite
        retention_hours: 168
        sample_interval_seconds: 60
        host:
          monitored_filesystems:
            - /mnt/root
            - /mnt/var
      """
    When a disk usage poll observes the mounts filled as follows
      | path      | percent |
      | /mnt/root | 95      |
      | /mnt/var  | 40      |
    Then no "alert.normalized" event is published
    When I call the RPC get_alert_subscription_catalog on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "source_id": "edge-1",
        "categories": []
      }
      """
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      []
      """

  Scenario: Without a host block the alert RPCs stay empty
    Given the kontiki-host is running with the following configuration
      """
      kontiki:
        service_name: edge-1
        amqp:
          url: amqp://guest:guest@localhost/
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
            filename: /tmp/kontiki-host.log
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: /tmp/kontiki-host.sqlite
        retention_hours: 168
        sample_interval_seconds: 60
      """
    When I call the RPC get_alert_subscription_catalog on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      {
        "source_id": "edge-1",
        "categories": []
      }
      """
    When I call the RPC list_open_alerts on the kontiki-host with the following arguments
      """
      {}
      """
    Then the kontiki-host RPC call succeeds
    And the kontiki-host RPC response is
      """
      []
      """
