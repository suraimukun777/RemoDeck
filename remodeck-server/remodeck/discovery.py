import socket
import io
import qrcode


def get_local_ip() -> str:
    """Get the local IP address by connecting to an external address."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except OSError:
        return "127.0.0.1"


def build_ws_url(ip: str, port: int) -> str:
    return f"ws://{ip}:{port}"


def generate_qr_text(url: str) -> str:
    """Generate QR code as ASCII text for terminal display."""
    qr = qrcode.QRCode(
        version=1,
        error_correction=qrcode.constants.ERROR_CORRECT_L,
        box_size=1,
        border=1,
    )
    qr.add_data(url)
    qr.make(fit=True)
    f = io.StringIO()
    qr.print_ascii(out=f)
    return f.getvalue()
