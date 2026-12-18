"""Device selection for the mixer. Quickshell handles levels directly via PipeWire."""
import json
import os
from pathlib import Path
import re
import selectors
import shutil
import subprocess
import sys
import time

SETTINGS = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "waybar/mixer.json"
ENV = dict(os.environ, LC_ALL="C")
HEAD = re.compile(r"head(phones?|set)|ear(bud|phone)|handsfree|handset|blackwire|airpods", re.I)


def pactl(*args):
    return subprocess.check_output(["pactl", *map(str, args)], text=True,
                                   env=ENV, timeout=4).strip()


def items(kind):
    return json.loads(pactl("-f", "json", "list", kind))


def routes(devices):
    """Expand analogue ports. Several ports can share the same PipeWire node."""
    result = []
    for dev in devices:
        name = dev["name"]
        if name.endswith(".monitor"):
            continue
        props = dev.get("properties", {})
        bus = props.get("device.bus", "")
        bt = name.startswith("bluez") or bus == "bluetooth"
        usb = ".usb-" in name or bus == "usb"
        builtin = not (bt or usb) and (".pci-" in name or bus == "pci")
        ports = dev.get("ports") or []
        if isinstance(ports, dict):
            ports = [dict(p, name=k) for k, p in ports.items()]
        for p in ports or [{}]:
            port = p.get("name", "")
            status = p.get("availability", p.get("available", "unknown"))
            if status in ("not available", "no", False):
                continue
            active = not port or port == dev.get("active_port")
            info = " ".join([port, p.get("type") or "", p.get("description") or ""])
            device = dev.get("description") or name
            headset = bool(HEAD.search(info) or ((usb or bt) and HEAD.search(
                device + " " + props.get("device.form_factor", "") + " " + props.get("device.icon_name", ""))))
            if bt and not re.search("speaker|car.audio|hifi", info + " " + props.get("device.form_factor", ""), re.I):
                headset = True
            if usb and re.search(r"JKY_Technology_.*HIFI_Audio|Generic_BSX_USB_Audio", name, re.I):
                headset = True  # Local USB audio adapters can advertise a generic port.
            if builtin and headset and not active and status not in ("available", "yes", True):
                continue
            internal = builtin and bool(re.search("speaker|internal-mic|internal mic", info, re.I))
            label = p.get("description") or device
            if builtin:
                if "speaker" in port:
                    label = "Haut-parleurs"
                elif "headphones" in port:
                    label = "Casque filaire"
                elif "internal-mic" in port:
                    label = "Micro interne"
                elif headset:
                    label = "Micro du casque"
            else:
                label = device + (" · " + label if len(ports) > 1 and label != device else "")
            result.append(dict(key=name + "|" + port, name=name, port=port, active=active,
                               label=label, headset=headset, internal=internal, index=dev["index"],
                               muted=dev.get("mute", False), state=dev.get("state"),
                               volume=max((c.get("value", 0) for c in dev.get("volume", {}).values()),
                                          default=None),
                               card=props.get("device.id") or props.get("alsa.card") or
                               re.sub(r"^(alsa|bluez)_(input|output)\.", "", name).rsplit(".", 1)[0]))
    return result


def preferred_mic(output, inputs):
    if output["headset"]:
        same = [d for d in inputs if d["card"] == output["card"] and not d["internal"]
                and "linein" not in d["port"] and "line-in" not in d["port"]]
        if same:
            return max(same, key=lambda d: (d["headset"], d["active"]))
    return next((d for d in inputs if d["internal"]), None)


def pause_players():
    # MPD may be running without its MPRIS bridge. Both commands are explicit
    # pauses, never toggles. A missing player should not prevent rerouting.
    results = {}
    players = {}
    for command in (["rmpc", "pause"], ["playerctl", "--all-players", "pause"]):
        if not shutil.which(command[0]):
            continue
        try:
            players[command[0]] = subprocess.Popen(command, stdout=subprocess.DEVNULL,
                                                   stderr=subprocess.DEVNULL)
        except OSError:
            results[command[0]] = "failed"
    for name, proc in players.items():
        try:
            results[name] = proc.wait(timeout=1)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            results[name] = "timeout"
    return results


def default_sink():
    try:
        return pactl("get-default-sink")
    except subprocess.CalledProcessError:
        # The default can be empty between a USB removal and WirePlumber's
        # next graph update. We still need to handle the unplug.
        return ""


def select(kind, target, devices, *, restore=False):
    name = target["name"]
    if target["port"] and (restore or not target["active"]):
        pactl(f"set-{kind}-port", name, target["port"])
    pactl(f"set-default-{kind}", name)
    if restore and target["state"] == "SUSPENDED":
        pactl("suspend-sink", name, "0")
    # WirePlumber follows the default for native streams. Move Pulse clients
    # explicitly as well, excluding monitor recordings (Cava, screen capture).
    stream = "sink-input" if kind == "sink" else "source-output"
    known = {str(d["index"]) for d in devices}
    for app in items(stream + "s"):
        current = str(app.get(kind))
        if current == str(target["index"]) or (kind == "source" and current not in known):
            continue
        try:
            pactl("move-" + stream, app["index"], name)
        except subprocess.CalledProcessError:
            pass  # The stream may have ended in the meantime.


class Router:
    def __init__(self):
        self.prefs = {"auto": True, "pause": False}
        try:
            saved = json.loads(SETTINGS.read_text())
            self.prefs.update({k: saved[k] for k in self.prefs if isinstance(saved.get(k), bool)})
        except (OSError, ValueError, AttributeError):
            pass
        self.previous = None
        self.current = None
        self.mic_pending = None
        self.retry_at = None
        self.attempt = 0
        self.report = {}
        self.removed = False

    def unplug(self):
        if self.removed or not self.prefs["auto"]:
            return
        self.removed = True
        self.attempt = 0
        self.report = {"time": time.strftime("%Y-%m-%d %H:%M:%S"),
                       "pause": pause_players() if self.prefs["pause"] else None}
        self.retry_at = time.monotonic() + 0.35

    def removed_sink(self, index):
        # Don't wait for card events or for the new default to appear to pause.
        active = (self.previous or {}).get(self.current)
        if active and active["index"] == index:
            self.unplug()

    def check_speaker(self, outputs, default):
        """Check the physical port and the clients after WirePlumber has settled."""
        speaker = next((d for d in outputs if d["internal"]), None)
        ready = bool(speaker and speaker["active"] and speaker["name"] == default)
        playing = [a for a in items("sink-inputs") if not a.get("corked")]
        pending = [a for a in playing if not speaker or str(a.get("sink")) != str(speaker["index"])]
        if ready and speaker["state"] == "SUSPENDED" and playing:
            ready = False
        self.report.update(attempt=self.attempt, default_ok=ready,
                           port=speaker["port"] if speaker and speaker["active"] else None,
                           muted=speaker["muted"] if speaker else None,
                           volume=speaker["volume"] if speaker else None,
                           state=speaker["state"] if speaker else None,
                           playing=len(playing), misplaced=len(pending))
        try:
            SETTINGS.parent.mkdir(parents=True, exist_ok=True)
            SETTINGS.with_name("last-unplug.json").write_text(json.dumps(self.report) + "\n")
        except OSError as err:
            print(err, file=sys.stderr)
        if (ready and not pending) or self.attempt >= 3:
            self.retry_at = None
            return None
        return speaker

    def refresh(self, command=None):
        outputs = routes(items("sinks"))
        inputs = routes(items("sources"))
        default = default_sink()
        selected = next((d for d in outputs if d["name"] == default and d["active"]), None)
        heads = {d["key"]: d for d in outputs if d["headset"]}
        old = self.previous if self.previous is not None else heads
        added = [h for key, h in heads.items() if key not in old]
        # A USB adapter can return with the same name before the first refresh.
        if self.removed and self.current in heads:
            added.append(heads[self.current])
        if self.current in old and self.current not in heads:
            self.unplug()
        self.previous = heads
        if selected or self.current not in heads:
            self.current = selected["key"] if selected else None
        target = None
        mic = None
        if command in self.prefs:
            self.prefs[command] = not self.prefs[command]
            SETTINGS.parent.mkdir(parents=True, exist_ok=True)
            tmp = SETTINGS.with_suffix(".tmp")
            tmp.write_text(json.dumps(self.prefs) + "\n")
            tmp.replace(SETTINGS)
            if command == "auto":
                self.retry_at = None
                self.removed = False
                if self.prefs["auto"]:
                    added = list(heads.values())
        elif command:
            self.retry_at = None
            self.removed = False
            target = next((d for d in outputs if d["key"] == command), None)
            mic = next((d for d in inputs if d["key"] == command), None)
            self.mic_pending = None

        restore = False
        if self.prefs["auto"] and command in (None, "auto", "pause"):
            if added:
                target = added[-1]
                self.retry_at = None
                self.removed = False
            elif self.removed:
                self.removed = False
                target = next((d for d in outputs if d["internal"]), None)
                restore = True
            elif self.retry_at is not None and time.monotonic() >= self.retry_at:
                self.retry_at = time.monotonic() + 0.5
                target = self.check_speaker(outputs, default)
                restore = True
            elif self.mic_pending and selected and selected["key"] == self.mic_pending:
                mic = preferred_mic(selected, inputs)
                if mic and mic["internal"]:
                    mic = None
        if restore and self.retry_at is not None:
            self.attempt += 1
            self.retry_at = time.monotonic() + 0.4 * self.attempt
        if target:
            select("sink", target, outputs, restore=restore)
            self.current = target["key"]
            if self.prefs["auto"] and (target["headset"] or target["internal"]):
                mic = preferred_mic(target, inputs)
                self.mic_pending = target["key"] if target["headset"] else None
        if mic:
            select("source", mic, inputs)
            if not mic["internal"]:
                self.mic_pending = None
        if target or mic:
            outputs = routes(items("sinks"))
            inputs = routes(items("sources"))
        return dict(self.prefs, outputs=outputs, inputs=inputs)


def main():
    router = Router()
    with selectors.DefaultSelector() as selector:
        selector.register(sys.stdin, selectors.EVENT_READ)
        listener = subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, env=ENV)
        selector.register(listener.stdout, selectors.EVENT_READ)
        deadline = time.monotonic()
        buffers = {sys.stdin: b"", listener.stdout: b""}
        try:
            while True:
                timers = [t for t in (deadline, router.retry_at) if t is not None]
                delay = max(0, min(timers) - time.monotonic()) if timers else None
                events = selector.select(delay)
                commands = []
                for key, _ in events:
                    channel = key.fileobj
                    chunk = os.read(key.fd, 65536)
                    if not chunk:
                        return
                    *lines, buffers[channel] = (buffers[channel] + chunk).split(b"\n")
                    for line in lines:
                        if channel is sys.stdin:
                            commands.append(json.loads(line))
                        elif re.search(rb"on (card|server) |'(new|remove)' on (sink|source) ", line):
                            removal = re.search(rb"'remove' on sink #(\d+)", line)
                            if removal:
                                router.removed_sink(int(removal[1]))
                            soon = time.monotonic() + (0.05 if removal else 0.20)
                            deadline = min(deadline or soon, soon)
                now = time.monotonic()
                if ((deadline is not None and now >= deadline)
                        or (router.retry_at is not None and now >= router.retry_at)):
                    deadline = None
                    commands.append(None)
                for command in commands:
                    try:
                        print(json.dumps(router.refresh(command)), flush=True)
                    except (OSError, ValueError, subprocess.SubprocessError) as err:
                        print(err, file=sys.stderr)
                        if router.retry_at is not None:
                            router.retry_at = time.monotonic() + 0.6 if router.attempt < 3 else None
                            router.attempt += 1
                        print('{"error":true}', flush=True)
        finally:
            listener.terminate()
            listener.wait()


if __name__ == "__main__":
    main()
