"""Tests for the power tool's pure parts (no live Hyprland or battery needed)."""

from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path

SPEC = Path(__file__).resolve().parent.parent / "scripts" / "power.py"
spec = importlib.util.spec_from_file_location("power", SPEC)
power = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(power)


class SummarizeTest(unittest.TestCase):
    def test_average_and_range(self):
        result = power.summarize([8.0, 10.0, 12.0], 30.0, 1, energy_wh=50.0)
        self.assertEqual(result["samples"], 3)
        self.assertEqual(result["avg_w"], 10.0)
        self.assertEqual(result["median_w"], 10.0)
        self.assertEqual((result["min_w"], result["max_w"]), (8.0, 12.0))
        self.assertEqual(result["est_runtime_h"], 5.0)

    def test_empty_window(self):
        self.assertEqual(power.summarize([], 30.0, None), {"samples": 0})

    def test_no_energy_means_no_runtime_estimate(self):
        self.assertIsNone(power.summarize([10.0], 5.0, None)["est_runtime_h"])


class DeltaTest(unittest.TestCase):
    def test_delta_is_positive_when_later_window_draws_less(self):
        self.assertAlmostEqual(power.delta_pct(12.0, 9.6), 20.0)
        self.assertAlmostEqual(power.delta_pct(10.0, 10.0), 0.0)
        self.assertEqual(power.delta_pct(0.0, 5.0), 0.0)


class AbFlowTest(unittest.TestCase):
    def test_ab_measures_then_restores_even_with_an_exception_path(self):
        state = {"on": False}
        calls: list[str] = []
        saved = {name: getattr(power, name) for name in
                 ("ac_online", "load_state", "save_on", "save_off", "sample_window",
                  "battery", "record")}
        try:
            power.ac_online = lambda: False
            power.load_state = lambda: {"active": False}
            power.battery = lambda: {"capacity": 90, "status": "Discharging",
                                     "power_w": 10.0, "energy_wh": 50.0}

            def sample(seconds, interval=5.0):
                return [9.6, 9.6, 9.6] if state["on"] else [12.0, 12.0, 12.0]

            power.sample_window = sample
            power.save_on = lambda deep=False: (calls.append("on"), state.update(on=True))
            power.save_off = lambda: (calls.append("off"), state.update(on=False))
            power.record = lambda label, result: calls.append(label)

            self.assertEqual(power.ab(1.0, False), 0)
        finally:
            for name, fn in saved.items():
                setattr(power, name, fn)
        # save_off runs in the finally before the result is recorded.
        self.assertEqual(calls, ["baseline", "on", "off", "save"])
        self.assertFalse(state["on"])


class BatteryTest(unittest.TestCase):
    def test_reads_capacity_status_and_watts(self):
        with tempfile.TemporaryDirectory() as tmp:
            bat = Path(tmp) / "BAT0"
            bat.mkdir()
            (bat / "capacity").write_text("63\n")
            (bat / "status").write_text("Discharging\n")
            (bat / "current_now").write_text("1000000\n")
            (bat / "voltage_now").write_text("12000000\n")
            original = power.POWER_SUPPLY
            power.POWER_SUPPLY = Path(tmp)
            try:
                info = power.battery()
            finally:
                power.POWER_SUPPLY = original
        self.assertEqual(info["capacity"], 63)
        self.assertEqual(info["status"], "Discharging")
        self.assertAlmostEqual(info["power_w"], 12.0)


class LeversTest(unittest.TestCase):
    def test_every_lever_has_an_off_and_on_value(self):
        for option, (label, off, on) in power.LEVERS.items():
            self.assertTrue(option)
            self.assertTrue(label)
            self.assertEqual((off, on), ("false", "true"))


if __name__ == "__main__":
    unittest.main()
