"""Pause GPU work while the laptop battery is low.

The laptop's charger does not keep up with full GPU load, so the battery slowly drains during
long runs. `BatteryGuard` is called between units of work (evaluation batches, training steps):
when the charge is below `low` percent, it waits, with the GPU idle, until the charge is back
at `high` percent. The charger then has the whole power budget for the battery.

The charge is read from Linux sysfs (`/sys/class/power_supply/BAT*/capacity`). On a machine
without a battery (the RTX 5090 machine, cloud VMs) the guard does nothing.
"""

from __future__ import annotations

import time
from collections.abc import Callable
from pathlib import Path

POWER_SUPPLY = Path("/sys/class/power_supply")


def read_battery_percent(root: Path = POWER_SUPPLY) -> int | None:
    """Charge of the first battery in percent, or `None` if there is no battery.

    :param root: The sysfs power-supply folder.
    :returns: The charge, 0-100.
    """
    for capacity in sorted(root.glob("BAT*/capacity")):
        try:
            return int(capacity.read_text().strip())
        except (OSError, ValueError):
            continue
    return None


class BatteryGuard:
    """Waits while the battery is low (see the module docstring).

    :param low: Start waiting when the charge is below this percentage.
    :param high: Stop waiting when the charge has reached this percentage.
    :param poll_seconds: Time between two readings while waiting.
    :param read: Function that returns the charge (for tests).
    :param sleep: Sleep function (for tests).
    :raises ValueError: If `low` > `high` or a value is outside 0-100.
    """

    def __init__(
        self,
        low: int,
        high: int,
        poll_seconds: float = 60.0,
        read: Callable[[], int | None] = read_battery_percent,
        sleep: Callable[[float], None] = time.sleep,
    ) -> None:
        if not 0 <= low <= high <= 100:
            raise ValueError(f"need 0 <= low <= high <= 100, got {low}, {high}")
        self.low = low
        self.high = high
        self.poll_seconds = poll_seconds
        self.read = read
        self.sleep = sleep
        self.waited_seconds = 0.0

    def wait_if_low(self) -> float:
        """Waits until the charge is back at `high` if it is below `low` now.

        :returns: Seconds waited (0 if the charge was fine or there is no battery).
        """
        charge = self.read()
        if charge is None or charge >= self.low:
            return 0.0
        print(f"Battery {charge}% < {self.low}%: pausing until {self.high}%.", flush=True)
        waited = 0.0
        while charge is not None and charge < self.high:
            self.sleep(self.poll_seconds)
            waited += self.poll_seconds
            charge = self.read()
        print(f"Battery {charge}%: resuming after {waited / 60:.0f} min.", flush=True)
        self.waited_seconds += waited
        return waited
