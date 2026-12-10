# Network readings: interface errors and drops, TCP retransmissions and resets.
from pathlib import Path

_RX_ERRORS = 2
_RX_DROPS = 3
_TX_ERRORS = 10
_TX_DROPS = 11


def read_net(net_path):
    root = Path(net_path)
    return {
        "interfaces": _dev((root / "dev").read_text()),
        **_snmp((root / "snmp").read_text()),
    }


# -----
# Internal
# -----


def _dev(text):
    interfaces = []
    for line in text.splitlines():
        if ":" not in line:
            continue
        name, raw = line.split(":", 1)
        name = name.strip()
        if name == "lo":
            continue
        numbers = raw.split()
        if len(numbers) <= _TX_DROPS:
            continue
        interfaces.append(
            {
                "name": name,
                "rx_errors": int(numbers[_RX_ERRORS]),
                "tx_errors": int(numbers[_TX_ERRORS]),
                "rx_drops": int(numbers[_RX_DROPS]),
                "tx_drops": int(numbers[_TX_DROPS]),
            }
        )
    return interfaces


def _snmp(text):
    headers = None
    values = None
    for line in text.splitlines():
        if not line.startswith("Tcp:"):
            continue
        parts = line.split()[1:]
        if headers is None:
            headers = parts
        else:
            values = parts
            break
    if not headers or not values:
        return {}
    columns = {name: int(values[index]) for index, name in enumerate(headers)}
    reading = {}
    if "RetransSegs" in columns:
        reading["tcp_retransmissions"] = columns["RetransSegs"]
    if "EstabResets" in columns:
        reading["tcp_resets"] = columns["EstabResets"]
    return reading
