# Monote for Omarchy

Sticky notes for the Omarchy bar, with optional sync to Monote Server. Notes and server settings are stored in `~/.local/share/Monote/`.

## Install

Use Omarchy’s plugin manager to install, enable, and place the widget:

```sh
omarchy plugin add https://github.com/zmata535-dev/monote-omarchy.git --enable
```

The manifest defaults to the right side of the bar. Press **Super+M** to open Monote; when it is already open, press again to move it to the other side. Press **Super+Shift+H** to close it.

## Update

```sh
omarchy plugin update omarchy-monote
```

The About panel shows the installed version and checks GitHub release metadata for updates. The plugin uses Python 3’s standard library helper for LAN discovery and HTTP sync.
