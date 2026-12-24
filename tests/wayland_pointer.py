"""Private test-only virtual pointer client (wlroots protocol, no PyWayland)."""
import ctypes as C
import ctypes.util
import time


class Message(C.Structure):
    _fields_ = [("name", C.c_char_p), ("signature", C.c_char_p), ("types", C.c_void_p)]


class Interface(C.Structure):
    _fields_ = [("name", C.c_char_p), ("version", C.c_int),
                ("method_count", C.c_int), ("methods", C.POINTER(Message)),
                ("event_count", C.c_int), ("events", C.POINTER(Message))]


def make_interface(name, methods):
    messages = (Message * len(methods))(*(Message(n, s, None) for n, s in methods))
    return Interface(name, 1, len(messages), messages, 0, None)


POINTER = make_interface(b"zwlr_virtual_pointer_v1", [
    (b"motion", b"uff"), (b"motion_absolute", b"uuuuu"),
    (b"button", b"uuu"), (b"axis", b"uuf"), (b"frame", b""),
    (b"axis_source", b"u"), (b"axis_stop", b"uu"),
    (b"axis_discrete", b"uufi"), (b"destroy", b""),
])
MANAGER = make_interface(b"zwlr_virtual_pointer_manager_v1", [
    (b"create_virtual_pointer", b"?on"), (b"destroy", b""),
])


class VirtualPointer:
    def __init__(self):
        lib = C.CDLL(ctypes.util.find_library("wayland-client") or "libwayland-client.so.0")
        self.lib = lib
        for name, result, args in (
            ("wl_display_connect", C.c_void_p, [C.c_char_p]),
            ("wl_display_disconnect", None, [C.c_void_p]),
            ("wl_display_roundtrip", C.c_int, [C.c_void_p]),
            ("wl_proxy_add_listener", C.c_int, [C.c_void_p, C.c_void_p, C.c_void_p]),
            ("wl_proxy_marshal_flags", C.c_void_p, [C.c_void_p, C.c_uint, C.POINTER(Interface), C.c_uint, C.c_uint]),
        ):
            f = getattr(lib, name)
            f.restype, f.argtypes = result, args
        self.display = lib.wl_display_connect(None)
        if not self.display:
            raise RuntimeError("no Wayland display")
        self.registry = self.marshal(self.display, 1, C.byref(Interface.in_dll(lib, "wl_registry_interface")), 1, 0, C.c_void_p())
        self.name = None

        @C.CFUNCTYPE(None, C.c_void_p, C.c_void_p, C.c_uint, C.c_char_p, C.c_uint)
        def global_(data, registry, name, interface, version):
            if interface == MANAGER.name:
                self.name = name

        @C.CFUNCTYPE(None, C.c_void_p, C.c_void_p, C.c_uint)
        def removed(data, registry, name):
            pass

        self.callbacks = global_, removed
        self.listener = (C.c_void_p * 2)(*[C.cast(cb, C.c_void_p) for cb in self.callbacks])
        lib.wl_proxy_add_listener(self.registry, self.listener, None)
        lib.wl_display_roundtrip(self.display)
        if self.name is None:
            self.close()
            raise RuntimeError("virtual pointer protocol unavailable")
        self.manager = self.marshal(self.registry, 0, C.byref(MANAGER), 1, 0,
                                    C.c_uint(self.name), C.c_char_p(MANAGER.name), C.c_uint(1), C.c_void_p())
        self.pointer = self.marshal(self.manager, 0, C.byref(POINTER), 1, 0, C.c_void_p(), C.c_void_p())
        lib.wl_display_roundtrip(self.display)

    def marshal(self, *args):
        return self.lib.wl_proxy_marshal_flags(*args)

    def send(self, opcode, *args):
        self.marshal(self.pointer, opcode, None, 1, 0, *(C.c_uint(a) for a in args))

    def click(self, x, y, width, height):
        timestamp = int(time.monotonic() * 1000) & 0xFFFFFFFF
        self.send(1, timestamp, x, y, width, height)
        self.send(4)
        self.lib.wl_display_roundtrip(self.display)
        # Allow the compositor to deliver pointer-enter before the press;
        # don't collapse move/press/release into one synthetic render frame.
        time.sleep(.05)
        for state in (1, 0):
            self.send(2, timestamp, 0x110, state)  # BTN_LEFT
            self.send(4)
            self.lib.wl_display_roundtrip(self.display)
            time.sleep(.05)

    def close(self):
        if self.display:
            self.lib.wl_display_disconnect(self.display)
            self.display = None
