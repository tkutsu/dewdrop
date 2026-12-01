"""Copy current shell sources before each test applies its own substitutions."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]


def require_live():
    """Skip a test that drives the real session unless asked for by name.

    These map windows on the desktop or move the real pointer and keyboard,
    so a bulk run must not start them by accident.
    """
    if os.environ.get("DEWDROP_LIVE") != "1" or not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: drives the live session; run with DEWDROP_LIVE=1 in a Wayland session")
        sys.exit(0)


def read_settings(target):
    """A fixture's settings.json, past the comment lines Settings.set writes."""
    lines = (Path(target) / "settings.json").read_text().splitlines()
    return json.loads("\n".join(line for line in lines if not line.lstrip().startswith("//")))


def fixture_root(path):
    """Create the shared module parents for a standalone QML fixture."""
    target = Path(path)
    for directory in ("src/core", "src/bar", "src/lib"):
        (target / directory).mkdir(parents=True, exist_ok=True)
    return target


def copy_shell(target):
    """Include tracked and new files without copying ignored machine state."""
    target = fixture_root(target)
    files = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
    ).decode().split("\0")
    for name in files:
        source = ROOT / name
        if name and source.is_file():
            destination = target / name
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, destination)
    (target / "settings.json").write_text("{}\n")
    # The default wallpaper folder is under $HOME, and the Wallpaper service
    # saves its state there once Settings' switches are pressed.
    defaults = target / "settings.default.json"
    if defaults.is_file():
        text = defaults.read_text()
        line = '"wallpaperDir": "~/Pictures/Wallpapers",'
        assert line in text, "settings.default.json's wallpaperDir moved"
        defaults.write_text(text.replace(line, '"wallpaperDir": ' + json.dumps(str(target / "wallpapers")) + ","))
    offscreen_meters(target)


def offscreen_meters(target):
    """Give Ink's and Stills' meters plain windows: the offscreen platform has no layer shell.

    Never writes through a link: a fixture that links the checkout's services/
    gets a real directory of links instead, and each meter becomes a real file.
    """
    services = Path(target) / "src/services"
    if services.is_symlink():
        checkout = services.resolve()
        services.unlink()
        services.mkdir()
        for item in checkout.iterdir():
            (services / item.name).symlink_to(item)
    shell_only = ("anchors.top:", "anchors.left:", "exclusionMode:", "mask: Region", "WlrLayershell.")
    for name in ("Ink.qml", "Stills.qml"):
        path = services / name
        if not path.exists():
            continue
        lines = path.read_text().replace("    PanelWindow {", "    FloatingWindow {", 1).splitlines()
        path.unlink()
        path.write_text("\n".join(line for line in lines if not line.strip().startswith(shell_only)) + "\n")


def shell_env(target, **overrides):
    """Keep display connections and all writable XDG paths inside the fixture."""
    target = fixture_root(target)
    runtime = target / "runtime"
    runtime.mkdir(mode=0o700, exist_ok=True)
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               XDG_RUNTIME_DIR=str(runtime), XDG_CONFIG_HOME=str(target / "config"),
               XDG_STATE_HOME=str(target / "state"), XDG_DATA_HOME=str(target / "data"),
               XDG_CACHE_HOME=str(target / "cache"))
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS"):
        env.pop(key, None)
    env.update(overrides)
    return env
