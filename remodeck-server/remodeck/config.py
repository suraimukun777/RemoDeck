from dataclasses import dataclass


@dataclass
class Config:
    host: str = "0.0.0.0"
    port: int = 8765
    heartbeat_interval: int = 5
    heartbeat_timeout: int = 3
    mouse_sensitivity: float = 1.0
    mouse_acceleration: bool = True
    clipboard_poll_interval: float = 1.0
