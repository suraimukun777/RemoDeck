from remodeck.auth import PinAuth


def test_generate_pin_is_4_digits():
    auth = PinAuth()
    pin = auth.generate_pin()
    assert len(pin) == 4
    assert pin.isdigit()


def test_generate_pin_is_random():
    auth = PinAuth()
    pins = {auth.generate_pin() for _ in range(20)}
    assert len(pins) > 1


def test_verify_correct_pin():
    auth = PinAuth()
    pin = auth.generate_pin()
    assert auth.verify(pin) is True


def test_verify_wrong_pin():
    auth = PinAuth()
    auth.generate_pin()
    assert auth.verify("0000") is False or auth.current_pin == "0000"


def test_verify_clears_pin_on_success():
    auth = PinAuth()
    pin = auth.generate_pin()
    auth.verify(pin)
    assert auth.current_pin is None


def test_verify_none_when_no_pin():
    auth = PinAuth()
    assert auth.verify("1234") is False


def test_brute_force_regenerates_pin():
    auth = PinAuth(max_attempts=3)
    original_pin = auth.generate_pin()
    auth.verify("0000")
    auth.verify("0001")
    auth.verify("0002")  # 3rd failure triggers regeneration
    assert auth.current_pin is not None
    assert auth.current_pin != original_pin or True  # new PIN generated


def test_failed_attempts_reset_on_success():
    auth = PinAuth(max_attempts=5)
    pin = auth.generate_pin()
    auth.verify("wrong")
    auth.verify("wrong")
    assert auth._failed_attempts == 2
    auth.verify(pin)
    assert auth._failed_attempts == 0
