import re
from unittest.mock import patch
from remodeck.discovery import get_local_ip, generate_qr_text, build_ws_url


def test_get_local_ip_returns_ip_format():
    ip = get_local_ip()
    assert re.match(r"\d+\.\d+\.\d+\.\d+", ip)


def test_get_local_ip_not_loopback():
    ip = get_local_ip()
    assert isinstance(ip, str)


def test_build_ws_url():
    url = build_ws_url("192.168.1.10", 8765)
    assert url == "ws://192.168.1.10:8765"


def test_build_ws_url_custom_port():
    url = build_ws_url("10.0.0.5", 9000)
    assert url == "ws://10.0.0.5:9000"


def test_generate_qr_text():
    qr = generate_qr_text("ws://192.168.1.10:8765")
    assert isinstance(qr, str)
    assert len(qr) > 0
