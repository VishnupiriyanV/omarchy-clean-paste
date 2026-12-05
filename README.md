# Clean Paste

An [Omarchy](https://omarchy.org) shell plugin that cleans the links you copy and
turns rich clipboard content into plain text.

- **Clean links.** Copy `https://site.com/a?id=5&utm_source=x&fbclid=Ab` and the
  clipboard becomes `https://site.com/a?id=5`. Tracking parameters (`utm_*`, `fbclid`,
  `gclid`, `msclkid`, `igsh`, `si`, `mc_eid` and more) are removed; other parameters and
  `#anchors` are kept.
- **Plain text.** Use the popup button, or run the IPC command below, to drop fonts,
  colours and HTML from whatever is on the clipboard. Then paste as usual.
- **Private.** No history, no network, nothing kept. It only reads the clipboard
  and rewrites it with `wl-copy`.

![Clean Paste in the bar, showing 3 links cleaned](screenshots/bar.png)

Only a single `http(s)` link is ever changed. Anything else you copy is left alone.

## Install

    omarchy plugin add https://github.com/VishnupiriyanV/omarchy-clean-paste.git --enable

Remove with `omarchy plugin remove vishnupiriyanv.clean-paste`. Needs `wl-clipboard`
(already part of Omarchy).

## Use

| Action | Result |
|---|---|
| Left-click the bar icon | Open the settings popup |
| Right-click the bar icon | Turn link cleaning on or off |
| Hover | Shows how many links were cleaned this session |

## Settings

Left-click the bar icon to open the popup:

![Clean Paste settings popup](screenshots/settings.png)

It has the two toggles, the two text fields, the
plain-text and Reset buttons, and a reminder of the key binding.

| Setting | Default | Meaning |
|---|---|---|
| `enabled` | on | Clean copied links |
| `notify` | off | Desktop notification when a link was cleaned |
| `extraParams` | empty | Extra parameter names to strip, comma separated |
| `allowDomains` | empty | Sites that are never touched (includes subdomains) |

The popup also has **Copy as plain text** and **Reset** buttons. The same options can be set
from a terminal, for example `omarchy bar set vishnupiriyanv.clean-paste notify true --json`,
or by editing the plugin's entry in `~/.config/omarchy/shell.json`.

## Key binding and IPC

    omarchy-shell vishnupiriyanv.clean-paste plain    # clipboard -> plain text
    omarchy-shell vishnupiriyanv.clean-paste toggle   # turn link cleaning on/off
    omarchy-shell vishnupiriyanv.clean-paste settings # open or close the popup

Add a key binding in `~/.config/hypr/bindings.lua` (this one is `SUPER + CTRL + SHIFT + V`):

    o.bind("SUPER + CTRL + SHIFT + V", "Copy as plain text", "omarchy-shell vishnupiriyanv.clean-paste plain")

## Limits

Clipboard text is handled only up to 64 KB (counted in bytes) and a read gives up after 2 seconds; larger, failed or timed-out reads are left alone and never written back. Each read briefly uses a temporary file (at most 64 KB) in `$XDG_RUNTIME_DIR`, which is deleted right away. Text goes to `wl-copy` through stdin, never on the command line, and is written only if the clipboard still holds what was read. Omarchy's clipboard manager may record a link before it is cleaned. A site that needs
a parameter that looks like tracking can be added to `allowDomains`.

## Tests

    node test.mjs

MIT licensed.
