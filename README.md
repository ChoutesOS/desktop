<p align="center">
  <img src="https://raw.githubusercontent.com/ChoutesOS/.profile/main/assets/banner.png" alt="ChoutesOS" width="100%">
</p>

<p align="center">
  <a href="https://choutes.com">Website</a> &nbsp;&middot;&nbsp;
  <a href="https://help.choutes.com">Help Center</a> &nbsp;&middot;&nbsp;
  <a href="https://blog.choutes.com">News</a> &nbsp;&middot;&nbsp;
  <a href="https://discord.gg/nYdsKv7Fra">Discord</a>
</p>

# ChoutesOS desktop

The source code of the ChoutesOS desktop: the shell, taskbar, Start menu, window manager, lock screen, window style and the parts that tie them together. It is based on KDE Plasma 6.8.4, with its own look, its own name and a simpler set of features.

## What is different

- Named ChoutesOS throughout. No other desktop name or logo appears to the user.
- No usage statistics or feedback reporting of any kind.
- The desktop and taskbar cannot be put into an editing mode by accident: no Edit Mode, no panel configuration and no widget adding. Taskbar styles and the rest are chosen in Settings.
- Black base colours with a deep purple accent.
- Every piece of text follows the system language, using the existing translations.

## Layout

| Folder | What it is |
|---|---|
| `workspace` | The shell: desktop, taskbar, notifications, lock and logout screens, session |
| `shell` | Desktop and taskbar widgets, Start menu, settings modules |
| `framework` | The library the shell and its widgets are built on |
| `compositor` | The window manager and compositor |
| `lockscreen` | The screen locker |
| `style` | The application and window style |
| `decoration` | The window decoration library |
| `integration` | Integration of Qt apps with the desktop |

Where each folder comes from is listed in [UPSTREAM.md](UPSTREAM.md).

## Building

The CI builds a pacman package of every component, in order, on the current base system. Each package is named `choutes-desktop-<folder>` and takes the place of the base-system package it replaces. To do the same by hand, as root in a container of the base system:

```bash
scripts/build-deps
scripts/build-packages
```

`build-packages` installs each package as soon as it is built, so use a container or a throwaway machine. The packages land in `/tmp/pkg`.

The package files are in [`pkg`](pkg). After importing a new upstream version, run `scripts/rebrand.py` again so new text gets the ChoutesOS name too.

## Licence

Each file keeps its upstream licence, mostly the GNU GPL or LGPL, version 2 or later. See [CREDITS.md](CREDITS.md).
