# Monote for Omarchy

Sticky notes for the Omarchy bar, with optional sync to Monote Server. Notes and server settings are stored in `~/.local/share/Monote/`.

## Install

Use Omarchy’s plugin manager to install, enable, and place the widget:

```sh
omarchy plugin add https://github.com/zmata535-dev/io.github.zmata535-dev.monote-omarchy.git --enable
```

The manifest defaults to the right side of the bar. Press **Super+M** to open Monote; when it is already open, press again to move it to the other side. Press **Super+Shift+H** to close it.

## Update

```sh
omarchy plugin update io.github.zmata535-dev.monote
```

The About panel shows the installed version and checks GitHub release metadata for updates. The plugin uses Python 3’s standard library helper for LAN discovery and HTTP sync.

## Push notes

Push submits the selected note to Monote Server for approval. Until the server accepts it, the server’s saved note stays unchanged and Monote shows **Pushed; waiting for server confirmation**. Accepting the push applies its content and metadata unless the server note has been deleted. A pushed deletion is an approval request: accepting it records a server tombstone, while rejecting it leaves the server note intact. Rejecting any pending push discards it; the local note remains on this device. For the same existing note pushed by multiple clients, changes to separate fields are merged against the server’s saved copy. If both pushes change the same field, the latest push wins for that field, and the merged result replaces the previous pending entry. For a new note with no server copy, the latest complete push replaces the pending copy because there is no server version to merge against; a delete request cancels that pending creation.

To request deletion from Quickshell, open the note, select **Delete**, then select **Push**. The note stays marked as a pending deletion until the server accepts it; use **Pull** to restore the current server copy.
