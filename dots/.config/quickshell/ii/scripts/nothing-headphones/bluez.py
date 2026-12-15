"""The BlueZ side of the Nothing vendor control channel.

BlueZ will not let you dial a serial profile directly: it resolves the RFCOMM
channel over SDP, and hands the connected file descriptor to a process that has
registered an ``org.bluez.Profile1`` object. So this module registers that
object, asks for ``Device1.ConnectProfile`` with the vendor UUID, and keeps the
one socket BlueZ returns.

Two ordering rules matter and are the reason this is not a dozen lines:

* ``ConnectProfile`` is issued with ``Connection.call``, never ``call_sync``.
  BlueZ only completes the call after this process's ``NewConnection`` handler
  has taken the fd and replied — a synchronous call on the same thread would
  wait for itself forever.
* ``NewConnection`` fires on the GLib main loop, so nothing here may block that
  loop. Socket reads run on their own thread; writes are serialised with one
  lock and bounded by a short select so a wedged channel cannot hang command
  handling.
"""

from __future__ import annotations

import errno
import os
import select
import socket
import threading

import gi

gi.require_version("GLib", "2.0")
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402

from protocol import FrameDecoder  # noqa: E402

VENDOR_UUID = "aeac4a03-dff5-498f-843a-34487cf133eb"

BUS_NAME = "org.bluez"
PROFILE_PATH = "/org/quickshell/ii/nothingheadphones"
PROFILE_MANAGER_IFACE = "org.bluez.ProfileManager1"
DEVICE_IFACE = "org.bluez.Device1"
PROPS_IFACE = "org.freedesktop.DBus.Properties"
OBJECT_MANAGER_IFACE = "org.freedesktop.DBus.ObjectManager"

CONNECT_TIMEOUT_S = 20
COMMAND_TIMEOUT_MS = 3000
WRITE_TIMEOUT_S = 2.0

PROFILE_XML = """
<node>
  <interface name="org.bluez.Profile1">
    <method name="Release"/>
    <method name="NewConnection">
      <arg name="device" type="o" direction="in"/>
      <arg name="fd" type="h" direction="in"/>
      <arg name="fd_properties" type="a{sv}" direction="in"/>
    </method>
    <method name="RequestDisconnection">
      <arg name="device" type="o" direction="in"/>
    </method>
  </interface>
</node>
"""


class LinkError(RuntimeError):
    """Anything that leaves the control channel unusable."""


class VendorLink:
    """One vendor SPP connection, owned for the helper's lifetime."""

    def __init__(self, address, on_frame, on_open, on_error, on_closed):
        self.address = address
        self._on_frame = on_frame
        self._on_open = on_open
        self._on_error = on_error
        self._on_closed = on_closed

        self._connection = None
        self._device_path = None
        self._socket = None
        self._reader = None
        self._write_lock = threading.Lock()
        self._state_lock = threading.Lock()
        self._profile_registered = False
        self._registration_id = None
        self._connect_returned = False
        self._opened = False
        self._closed = False
        self._timeout = None

    # --- opening ---------------------------------------------------------

    def open(self):
        try:
            self._open()
        except Exception as error:  # noqa: BLE001 - surfaced as a UI error
            self._fail(str(error))

    def _open(self):
        self._connection = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        self._device_path = self._find_device()
        if self._device_path is None:
            raise LinkError(f"Bluetooth device {self.address} was not found")
        if not self._device_property("Connected"):
            # The base link is the user's job; connecting it here would open a
            # second, unrelated audio path and is explicitly out of scope.
            raise LinkError("Bluetooth is not connected to the headphones")

        interface = Gio.DBusNodeInfo.new_for_xml(PROFILE_XML).interfaces[0]
        # register_object() returns the id that unregister_object() wants; it
        # does not take the object path back.
        self._registration_id = self._connection.register_object(
            PROFILE_PATH, interface, self._on_method_call, None, None
        )

        options = {
            "Name": GLib.Variant("s", "Nothing Headphone control"),
            "Role": GLib.Variant("s", "client"),
            "AutoConnect": GLib.Variant("b", False),
            "RequireAuthentication": GLib.Variant("b", False),
            "RequireAuthorization": GLib.Variant("b", False),
        }
        self._connection.call_sync(
            BUS_NAME, "/org/bluez", PROFILE_MANAGER_IFACE, "RegisterProfile",
            GLib.Variant("(osa{sv})", (PROFILE_PATH, VENDOR_UUID, options)),
            None, Gio.DBusCallFlags.NONE, COMMAND_TIMEOUT_MS, None,
        )
        self._profile_registered = True

        self._timeout = GLib.timeout_add_seconds(CONNECT_TIMEOUT_S, self._on_connect_timeout)
        # Asynchronous on purpose: NewConnection is dispatched on this loop
        # while BlueZ waits for our reply, so a sync call here deadlocks.
        self._connection.call(
            BUS_NAME, self._device_path, DEVICE_IFACE, "ConnectProfile",
            GLib.Variant("(s)", (VENDOR_UUID,)), None, Gio.DBusCallFlags.NONE,
            CONNECT_TIMEOUT_S * 1000, None, self._on_connect_profile,
        )

    def _find_device(self):
        result = self._connection.call_sync(
            BUS_NAME, "/", OBJECT_MANAGER_IFACE, "GetManagedObjects", None,
            GLib.VariantType("(a{oa{sa{sv}}})"), Gio.DBusCallFlags.NONE,
            COMMAND_TIMEOUT_MS, None,
        )
        objects = result.unpack()[0]
        for path, interfaces in objects.items():
            props = interfaces.get(DEVICE_IFACE)
            if not props:
                continue
            if str(props.get("Address", "")).upper() == self.address.upper():
                return path
        return None

    def _device_property(self, name):
        try:
            result = self._connection.call_sync(
                BUS_NAME, self._device_path, PROPS_IFACE, "Get",
                GLib.Variant("(ss)", (DEVICE_IFACE, name)),
                GLib.VariantType("(v)"), Gio.DBusCallFlags.NONE,
                COMMAND_TIMEOUT_MS, None,
            )
            return result.unpack()[0]
        except GLib.Error:
            return None

    def _on_connect_profile(self, connection, result):
        try:
            connection.call_finish(result)
        except GLib.Error as error:
            self._fail(error.message)
            return
        self._connect_returned = True
        self._maybe_open()

    def _on_connect_timeout(self):
        self._timeout = None
        if not self._opened:
            self._fail("Timed out connecting to the headphones")
        return GLib.SOURCE_REMOVE

    # --- Profile1 --------------------------------------------------------

    def _on_method_call(self, _connection, _sender, _path, _iface, method, params, invocation):
        if method == "NewConnection":
            try:
                _device, fd_index, _props = params.unpack()
                fd_list = invocation.get_message().get_unix_fd_list()
                fd = fd_list.get(fd_index) if fd_list is not None else -1
            except Exception as error:  # noqa: BLE001 - malformed BlueZ call
                invocation.return_dbus_error("org.bluez.Error.Failed", str(error))
                return

            if fd < 0:
                invocation.return_dbus_error("org.bluez.Error.Failed", "No file descriptor")
                return
            try:
                # The fd from the message is owned by Gio; dup before wrapping
                # it so the socket does not close underneath the fd list.
                control = socket.socket(fileno=os.dup(fd))
                # BlueZ hands this fd out non-blocking. The reader waits with
                # select() rather than treating an empty read as a failure.
                control.setblocking(False)
            except OSError as error:
                invocation.return_dbus_error("org.bluez.Error.Failed", str(error))
                return

            invocation.return_value(None)

            with self._state_lock:
                if self._closed or self._socket is not None:
                    control.close()
                    return
                self._socket = control
            self._maybe_open()
            return

        if method in ("Release", "RequestDisconnection"):
            invocation.return_value(None)
            self._request_shutdown("BlueZ closed the control channel")
            return

        invocation.return_dbus_error("org.bluez.Error.NotSupported", f"Unsupported method {method}")

    def _maybe_open(self):
        with self._state_lock:
            if self._opened or self._closed:
                return
            if not (self._connect_returned and self._socket):
                return
            self._opened = True
            if self._timeout is not None:
                GLib.source_remove(self._timeout)
                self._timeout = None
            self._reader = threading.Thread(
                target=self._read_loop, args=(self._socket,), daemon=True
            )
            self._reader.start()
        self._on_open()

    # --- socket ----------------------------------------------------------

    def _read_loop(self, control):
        decoder = FrameDecoder()
        while not self._closed:
            try:
                readable, _, _ = select.select([control], [], [], 0.5)
            except (OSError, ValueError):
                if self._closed:
                    return
                self._request_shutdown("Control channel read failed")
                return
            if not readable:
                continue
            try:
                chunk = control.recv(4096)
            except BlockingIOError:
                continue
            except OSError as error:
                if error.errno == errno.EAGAIN:
                    continue
                if self._closed:
                    return
                self._request_shutdown(f"Control channel read failed: {error}")
                return
            if not chunk:
                self._request_shutdown("The headphones closed the control channel")
                return
            for frame in decoder.push(chunk):
                try:
                    self._on_frame(frame)
                except Exception:  # noqa: BLE001 - a bad frame must not kill reads
                    pass

    def send(self, frame: bytes):
        """Write one frame. Raises LinkError when the channel is unusable."""
        with self._write_lock:
            control = self._socket
            if control is None or self._closed:
                raise LinkError("The control channel is not open")
            try:
                _, writable, _ = select.select([], [control], [], WRITE_TIMEOUT_S)
                if not writable:
                    raise LinkError("Timed out writing to the headphones")
                control.sendall(frame)
            except (OSError, ValueError) as error:
                raise LinkError(f"Writing to the headphones failed: {error}") from error

    # --- closing ---------------------------------------------------------

    def _fail(self, message):
        with self._state_lock:
            already_closed = self._closed
            self._closed = True
            control = self._socket
            self._socket = None
        if already_closed:
            return
        self._close_socket(control)
        self._unregister_safely()
        self._on_error(message)

    def _request_shutdown(self, reason):
        GLib.idle_add(self._shutdown, reason)

    def _shutdown(self, reason):
        with self._state_lock:
            if self._closed:
                return GLib.SOURCE_REMOVE
            self._closed = True
            control = self._socket
            self._socket = None
        self._close_socket(control)
        self._unregister_safely()
        self._on_closed(reason)
        return GLib.SOURCE_REMOVE

    def _close_socket(self, control):
        if control is None:
            return
        try:
            control.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        try:
            control.close()
        except OSError:
            pass

    def _unregister_safely(self):
        """Teardown must never raise: the caller still has to notify the UI."""
        try:
            self._unregister()
        except Exception:  # noqa: BLE001 - best effort, the link is already gone
            pass

    def _unregister(self):
        connection = self._connection
        if connection is None:
            return
        if self._profile_registered:
            try:
                connection.call_sync(
                    BUS_NAME, "/org/bluez", PROFILE_MANAGER_IFACE, "UnregisterProfile",
                    GLib.Variant("(o)", (PROFILE_PATH,)), None,
                    Gio.DBusCallFlags.NONE, COMMAND_TIMEOUT_MS, None,
                )
            except GLib.Error:
                # BlueZ may already have dropped it after Release.
                pass
            self._profile_registered = False
        registration_id = self._registration_id
        self._registration_id = None
        if registration_id is not None:
            try:
                connection.unregister_object(registration_id)
            except (GLib.Error, TypeError):
                pass

    def close(self):
        """Local teardown. Idempotent; never restarts anything."""
        with self._state_lock:
            if self._closed:
                return
            self._closed = True
            control = self._socket
            self._socket = None
        self._close_socket(control)
        self._unregister_safely()
