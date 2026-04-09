import asyncio
import json
import pytest
import websockets
from remodeck.server import RemoDeckServer
from remodeck.config import Config


@pytest.fixture
def config():
    return Config(port=28765, heartbeat_interval=1, heartbeat_timeout=1)


@pytest.mark.asyncio
async def test_full_session(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)
    pin = server.get_current_pin()

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        msg = json.loads(await ws.recv())
        assert msg["type"] == "auth_required"
        await ws.send(json.dumps({"type": "auth", "pin": pin}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "connected"
        await ws.send(json.dumps({"type": "ping"}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "pong"
        await ws.send(json.dumps({"type": "clipboard_sync", "text": "test"}))
        await ws.send(json.dumps({"type": "mouse_move", "dx": 0, "dy": 0}))

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
