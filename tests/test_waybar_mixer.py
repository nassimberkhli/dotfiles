"""Simulation des changements de sortie sans toucher à la session audio."""
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "files/waybar/mixer"))
import routing


def dev(index, name, port, **kw):
    return dict(index=index, name=name, ports=[dict(name=port, availability='available')], active_port=port, **kw)

class MixerRoutingTests(unittest.TestCase):

    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.spk = dev(59, 'alsa_output.pci-0000_04_00.6.analog-stereo', 'analog-output-speaker', state='RUNNING')
        self.usb = dev(130, 'alsa_output.usb-Headset.analog-stereo', 'analog-output-headphones')
        self.devices = [self.usb, self.spk]
        self.default = self.usb['name']
        self.streams = [dict(index=112, sink=130, corked=False)]
        self.calls = []
        self.t = 0
        for mock in [
            patch.object(routing, 'SETTINGS', Path(tmp.name) / 'mixer.json'),
            patch.object(routing, 'pactl', self.pactl),
            patch.object(routing, 'items', lambda kind: {
                'sinks': self.devices, 'sink-inputs': self.streams, 'sources': []
            }[kind]),
            patch.object(routing.time, 'monotonic', lambda: self.t),
            patch.object(routing, 'pause_players', lambda: self.calls.append('pause')),
        ]:
            mock.start()
            self.addCleanup(mock.stop)
        self.router = routing.Router()
        self.router.prefs['pause'] = True
        self.router.refresh()

    def pactl(self, *args):
        if args[0] == 'get-default-sink':
            if not self.default:
                raise subprocess.CalledProcessError(1, 'pactl')
            return self.default
        self.calls.append(args[0])
        if args[0] == 'set-default-sink':
            self.default = args[1]
        if args[0] == 'move-sink-input':
            self.streams[0]['sink'] = 59

    def step(self):
        self.t += 2
        self.router.refresh()

    def test_delayed_speaker(self):
        self.router.removed_sink(130)
        self.assertEqual(self.calls, ['pause'])
        self.devices = []
        self.default = ''
        self.router.refresh()
        self.devices = [self.spk]
        self.step()
        self.assertIn('set-sink-port', self.calls)
        self.assertEqual(self.default, self.spk['name'])
        self.assertEqual(self.streams[0]['sink'], 59)
        self.step()
        self.assertIsNone(self.router.retry_at)
        self.assertEqual(self.calls.count('pause'), 1)

    def test_suspended_and_late_stream(self):
        self.devices = [self.spk]
        self.router.refresh()
        self.spk['state'] = 'SUSPENDED'
        self.step()
        self.assertIn('suspend-sink', self.calls)
        self.spk['state'] = 'RUNNING'
        self.streams[0]['sink'] = 999
        self.step()
        self.assertEqual(self.streams[0]['sink'], 59)
        self.step()
        self.assertIsNone(self.router.retry_at)

    def test_replug(self):
        self.devices = [self.spk]
        self.router.refresh()
        self.devices.append(self.usb)
        self.step()
        self.assertIsNone(self.router.retry_at)
        self.assertEqual(self.default, self.usb['name'])

    def test_pause_off(self):
        self.router.prefs['pause'] = False
        self.devices = [self.spk]
        self.router.refresh()
        self.assertNotIn('pause', self.calls)
        self.assertIn('set-sink-port', self.calls)

    def test_replug_same_name(self):
        self.router.removed_sink(130)
        self.usb['index'] = 123
        self.router.refresh()
        self.assertEqual(self.default, self.usb['name'])
        self.assertIsNone(self.router.retry_at)

    def test_auto_off(self):
        self.router.prefs['auto'] = False
        self.router.removed_sink(130)
        self.devices = [self.spk]
        self.step()
        self.assertFalse(self.calls)

    def test_manual(self):
        self.devices = [self.spk]
        self.router.refresh()
        self.router.refresh(self.spk['name'] + '|analog-output-speaker')
        self.assertIsNone(self.router.retry_at)

    def test_bounded(self):
        self.devices = []
        self.default = ''
        for _ in range(6):
            self.step()
        self.assertIsNone(self.router.retry_at)
        self.assertFalse(self.router.report['default_ok'])

    def test_no_default(self):
        self.default = ''
        self.router.refresh()
        self.devices = [self.spk]
        self.step()
        self.assertEqual(self.calls.count('pause'), 1)
        self.assertIn('set-default-sink', self.calls)


if __name__ == "__main__":
    unittest.main()
