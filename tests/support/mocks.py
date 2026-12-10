from kontiki.messaging import Messenger, on_event, rpc
from kontiki.testing import MockService
from kontiki.testing.delegates.event_manager import EventManager
from kontiki.web import http

SENTINEL_MOCK = "sentinel-mock"
SENTINEL_MOCK_PORT = 18282
# Same URL as tests/integration/sentinel-heartbeat.feature.
SENTINEL_HEARTBEAT_PATH = "/watchdogs/prod/heartbeat"
SENTINEL_REGISTRY_FAIL = object()
SENTINEL_UNREACHABLE = "unreachable"


class NotificationPublisherMock(MockService):
    name = "notification-publisher"
    messenger = Messenger()

    @rpc
    async def publish_notification_requested(self, payload):
        channel = "email"
        if isinstance(payload, dict):
            channel = (payload.get("channel") or "email").strip() or "email"
        await self.messenger.publish(
            f"{channel}.alerting.notification.requested", payload
        )

    @rpc
    async def publish_event(self, event_type, payload):
        await self.messenger.publish(event_type, payload)


class AlertNormalizedEventCatcher(MockService):
    name = "alert-normalized-event-catcher"

    @on_event("alert.normalized")
    async def on_alert_normalized(self, payload):
        self.event_manager.store_event(
            {"event_type": "alert.normalized", "payload": payload}
        )


class ServiceRegistryMock(MockService):
    """Sole ServiceRegistry on the bus when tests use RabbitMQ only (make run-amqp)."""

    name = "ServiceRegistry"
    # RPC handlers receive the container, so the call list lives on the class.
    methods = []

    @rpc
    async def get_services(self, status=None):
        _ = status
        ServiceRegistryMock.methods.append("get_services")
        self.remote_call_manager.store_call_args()
        value = self.remote_call_manager.get_return_value()
        if value is SENTINEL_REGISTRY_FAIL:
            raise RuntimeError("scripted registry failure")
        return value

    @rpc
    async def get_events(self):
        ServiceRegistryMock.methods.append("get_events")
        self.remote_call_manager.store_call_args()
        return self.remote_call_manager.get_return_value()

    @rpc
    async def get_exceptions(self):
        ServiceRegistryMock.methods.append("get_exceptions")
        self.remote_call_manager.store_call_args()
        return self.remote_call_manager.get_return_value()

    @rpc
    async def list_failed_messages(self, service_name, name, limit):
        ServiceRegistryMock.methods.append("list_failed_messages")
        self.remote_call_manager.store_call_args(
            service_name=service_name, name=name, limit=limit
        )
        return self.remote_call_manager.get_return_value()


class AiMock(MockService):
    """Peer kontiki.peers.ai. Records a run request and answers on its session."""

    name = "kontiki-ai"
    messenger = Messenger()
    event_manager = EventManager()
    reply_session = None

    @on_event("ai.run.requested", in_session=True)
    async def on_requested(self, payload):
        # RPC handlers receive the container, so the session lives on the class.
        AiMock.reply_session = self.messenger.get_session()
        self.event_manager.store_event(
            {"event_type": "ai.run.requested", "payload": payload}
        )

    @rpc
    async def return_on_session(self, event_type, payload):
        await AiMock.reply_session.publish(event_type, payload)


class SentinelHttpMock(MockService):
    name = SENTINEL_MOCK

    @http(SENTINEL_HEARTBEAT_PATH, "POST")
    async def heartbeat(self, request):
        body = await request.read()
        self.http_manager.store_request(
            {
                "url": str(request.url),
                "headers": {str(key): value for key, value in request.headers.items()},
                "body": body.decode("utf-8"),
            }
        )
        response = self.http_manager.get_response()
        if response == SENTINEL_UNREACHABLE:
            request.transport.close()
            raise ConnectionResetError("sentinel unreachable")
        return response
