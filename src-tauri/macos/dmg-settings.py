"""Run dmgbuild from the repository root after packaging the macOS app."""
from pathlib import Path

mac = Path("src-tauri/macos")
app = Path("src-tauri/target/release/bundle/macos/Antigravity Island.app")
files = [str(app.resolve())]
symlinks = {"Applications": "/Applications"}
icon = str((app / "Contents/Resources/icon.icns").resolve())
background = str((mac / "installer.png").resolve())
window_rect = ((180, 150), (640, 394))
icon_locations = {app.name: (160, 201), "Applications": (480, 201)}
icon_size = 100
text_size = 13
default_view = "icon-view"
format = "ULFO"
filesystem = "HFS+"
