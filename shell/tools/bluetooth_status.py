"""One passive BlueZ snapshot. Never activate a service, scan or change a device."""
import json
import os
import re
import shutil
import subprocess
import sys

BLUEZ = "org.bluez"
MANAGER = "org.freedesktop.DBus.ObjectManager"
ADAPTER = BLUEZ + ".Adapter1"
DEVICE = BLUEZ + ".Device1"


def query(*args):
    try:
        p = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, timeout=3,
                           env={**os.environ, "LC_ALL": "C", "NO_COLOR": "1"}, text=True, errors="replace")
        return (p.returncode, p.stdout + p.stderr)
    except (OSError, subprocess.TimeoutExpired):
        return (-1, "")


def inactive_status():
    if shutil.which("systemctl"):
        _, unit = query("systemctl", "--system", "show", "-p", "LoadState", "--value", "bluetooth.service")
        if unit.strip() == "not-found":
            return "missing-service"
    return "service-offline"


def graph_status(graph):
    # busctl keeps the variant envelopes; Gio has already unpacked them.
    def prop(obj, key):
        val = obj.get(key)
        return val.get("data") if isinstance(val, dict) else val

    adapter = next(((path, iface[ADAPTER]) for path, iface in graph.items() if ADAPTER in iface), None)
    if not adapter:
        return "no-controller", []
    path, info = adapter
    powered = prop(info, "Powered")
    if type(powered) is not bool:
        return "unavailable", []
    if not powered:
        return "off", []
    devices = []
    for iface in graph.values():
        d = iface.get(DEVICE, {})
        mac = prop(d, "Address")
        if prop(d, "Adapter") != path or not isinstance(mac, str) or not re.fullmatch(r"(?:[\da-fA-F]{2}:){5}[\da-fA-F]{2}", mac):
            continue
        battery = prop(iface.get(BLUEZ + ".Battery1", {}), "Percentage")
        devices.append(dict(mac=mac, name=prop(d, "Alias") or prop(d, "Name") or mac,
                            icon=prop(d, "Icon") or "", connected=prop(d, "Connected") is True,
                            paired=prop(d, "Paired") is True,
                            battery=battery if type(battery) is int and 0 <= battery <= 100 else -1))
    devices.sort(key=lambda d: (not d["connected"], not d["paired"], d["name"]))
    return "on", devices


def snapshot():
    if not shutil.which("bluetoothctl"):  # Explicit power/scan/pair actions use this client.
        return "missing-tool", []
    bus = "org.freedesktop.DBus"
    path = "/org/freedesktop/DBus"
    if shutil.which("busctl"):
        # NameHasOwner never activates BlueZ. NO_AUTO_START also prevents a race
        # if the service exits between the ownership check and the snapshot.
        rc, reply = query("busctl", "--system", "call", bus, path, bus, "NameHasOwner", "s", BLUEZ)
        if rc or reply.strip() not in ("b true", "b false"):
            return "bus-unavailable", []
        if reply.strip() == "b false":
            return inactive_status(), []
        rc, reply = query("busctl", "--system", "--auto-start=no", "--json=short", "call",
                          BLUEZ, "/", MANAGER, "GetManagedObjects")
        if rc:
            return "unavailable", []
        try:
            return graph_status(json.loads(reply)["data"][0])
        except (ValueError, KeyError, TypeError, IndexError, AttributeError):
            return "unavailable", []
    # GIO is an optional non-systemd fallback. Both calls forbid activation.
    try:
        from gi.repository import Gio, GLib
    except (ImportError, ValueError):
        return "bus-unavailable", []
    try:
        conn = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        def call(dest, obj, interface, method, args=None):
            return conn.call_sync(dest, obj, interface, method, args, None,
                                  Gio.DBusCallFlags.NO_AUTO_START, 3000, None).unpack()[0]
        if not call(bus, path, bus, "NameHasOwner", GLib.Variant("(s)", (BLUEZ,))):
            return inactive_status(), []
    except GLib.Error:
        return "bus-unavailable", []
    try:
        return graph_status(call(BLUEZ, "/", MANAGER, "GetManagedObjects"))
    except GLib.Error:
        return "unavailable", []


if __name__ == "__main__":
    state, devices = snapshot()
    print(json.dumps({"state": state, "devices": devices}) if "--json" in sys.argv else state)
