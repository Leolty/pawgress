# What the window of the disk image looks like. Used by dmgbuild in scripts/build.sh.
files = ["build/Pawgress.app"]
symlinks = {"Applications": "/Applications"}
background = "App/dmg-background.tiff"
window_rect = ((240, 240), (600, 400))
icon_locations = {"Pawgress.app": (160, 190), "Applications": (440, 190)}
icon_size = 128
text_size = 13
