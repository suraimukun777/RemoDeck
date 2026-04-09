from remodeck.config import Config


def test_default_config():
    config = Config()
    assert config.port == 8765
    assert config.host == "0.0.0.0"
    assert config.heartbeat_interval == 5
    assert config.heartbeat_timeout == 3
    assert config.mouse_sensitivity == 1.0
    assert config.mouse_acceleration is True
    assert config.clipboard_poll_interval == 1.0


def test_custom_config():
    config = Config(port=9000, mouse_sensitivity=2.0)
    assert config.port == 9000
    assert config.mouse_sensitivity == 2.0
    assert config.host == "0.0.0.0"
