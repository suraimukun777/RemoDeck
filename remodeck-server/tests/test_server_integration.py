import asyncio
import json
import pytest
import websockets
from remodeck.server import RemoDeckServer
from remodeck.config import Config


@pytest.fixture
def config():
    return Config(port=18765, heartbeat_interval=1, heartbeat_timeout=1)


@pytest.mark.asyncio
async def test_server_starts_and_accepts_connection(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        msg = json.loads(await ws.recv())
        assert msg["type"] == "auth_required"

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass


@pytest.mark.asyncio
async def test_server_auth_flow(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    pin = server.get_current_pin()
    assert pin is not None

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        await ws.recv()  # auth_required
        await ws.send(json.dumps({"type": "auth", "pin": pin}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "connected"
        assert "hostname" in msg
        assert "os" in msg

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass


@pytest.mark.asyncio
async def test_server_rejects_wrong_pin(config):
    server = RemoDeckServer(config)
    task = asyncio.create_task(server.start())
    await asyncio.sleep(0.3)

    async with websockets.connect(f"ws://127.0.0.1:{config.port}") as ws:
        await ws.recv()  # auth_required
        await ws.send(json.dumps({"type": "auth", "pin": "0000"}))
        msg = json.loads(await ws.recv())
        assert msg["type"] == "error"

    server.stop()
    task.cancel()
    try:
        await task
    except asyncio.CancelledError:
        pass
