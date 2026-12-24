"""Runs Godot with real drawing but no window, no Dock icon and no sound, so nobody at the Mac notices.

Godot's embedded mode (made for the game panel in its editor) draws without a window, as long as it has a
debugger to talk to. This gives it one that listens to nothing. Usage: unseen.py SECONDS godot-arguments...
"""
import os, socket, struct, subprocess, sys, threading

GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"
SIZE = (700, 730)
ear = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
ear.bind(("127.0.0.1", 0))
ear.listen(4)
port = ear.getsockname()[1]


def packed(value):
    """A value the way Godot sends it: text, whole number, size or list."""
    if isinstance(value, str):
        text = value.encode()
        return struct.pack("<ii", 4, len(text)) + text + b"\0" * (-len(text) % 4)
    if isinstance(value, int):
        return struct.pack("<ii", 2, value)
    if isinstance(value, tuple):
        return struct.pack("<iii", 6, *value)
    return struct.pack("<ii", 28, len(value)) + b"".join(map(packed, value))


def swallow(line):
    size = packed(["embed:window_size", 1, [SIZE]])
    try:
        line.sendall(struct.pack("<i", len(size)) + size)
        while line.recv(65536):
            pass
    except OSError:
        pass


def listen():
    while True:
        try:
            line, _ = ear.accept()
        except OSError:
            return
        threading.Thread(target=swallow, args=(line,), daemon=True).start()


threading.Thread(target=listen, daemon=True).start()
command = ["nice", "-n", "10", GODOT, "--embedded", "--wid", "1", "--editor-pid", str(os.getpid()),
           "--remote-debug", f"tcp://127.0.0.1:{port}",
           "--ignore-error-breaks", "--audio-driver", "Dummy", "--disable-vsync", *sys.argv[2:]]
try:
    done = subprocess.run(command, timeout=float(sys.argv[1]), stdin=subprocess.DEVNULL)
    sys.exit(done.returncode)
except subprocess.TimeoutExpired:
    print("stopped: it took too long")
    sys.exit(124)
