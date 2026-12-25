# dmgbuild settings: Yapsmith on the left, Applications on the right, an arrow between them over the hills.
# Positions match the arrow drawn by make-assets.swift. Run by `./build.sh dmg`.
app = defines["app"]

files = [app]
symlinks = {"Applications": "/Applications"}
icon = "Assets/AppIcon.icns"
background = "Assets/dmg-background.tiff"
format = "UDZO"

window_rect = ((200, 200), (640, 400))
default_view = "icon-view"
show_toolbar = False
show_pathbar = False
show_sidebar = False
show_status_bar = False
icon_size = 128
text_size = 14
icon_locations = {"Yapsmith.app": (170, 190), "Applications": (470, 190)}
