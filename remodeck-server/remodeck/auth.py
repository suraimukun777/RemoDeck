import secrets


class PinAuth:
    def __init__(self, max_attempts: int = 5):
        self.current_pin: str | None = None
        self._max_attempts = max_attempts
        self._failed_attempts = 0

    def generate_pin(self) -> str:
        self.current_pin = f"{secrets.randbelow(10000):04d}"
        self._failed_attempts = 0
        return self.current_pin

    def verify(self, pin: str) -> bool:
        if self.current_pin is None:
            return False
        if pin == self.current_pin:
            self.current_pin = None
            self._failed_attempts = 0
            return True
        self._failed_attempts += 1
        if self._failed_attempts >= self._max_attempts:
            self.generate_pin()  # regenerate PIN after too many failures
        return False

    @property
    def is_locked_out(self) -> bool:
        return self._failed_attempts >= self._max_attempts
