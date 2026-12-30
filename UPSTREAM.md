# Upstream

The ChoutesOS desktop is built from these projects of the [KDE](https://kde.org) community. Each folder started as an exact copy of the project at the tag below; every change since then is a commit in this repository.

| Folder | Upstream project | Tag | Commit |
|---|---|---|---|
| `framework` | [libplasma](https://invent.kde.org/plasma/libplasma) | v6.8.4 | `3e0d12038f6e78a8f5f7cefeb1b1a7e5bd969f0c` |
| `workspace` | [plasma-workspace](https://invent.kde.org/plasma/plasma-workspace) | v6.8.4 | `11d97cc50dbfdbaead5b41d2145e26e1e4735d6f` |
| `shell` | [plasma-desktop](https://invent.kde.org/plasma/plasma-desktop) | v6.8.4 | `01c1dbab35ac4c89d0235ef0420924f2c8b0f6ad` |
| `compositor` | [kwin](https://invent.kde.org/plasma/kwin) | v6.8.4 | `0fc378024a1bc85c6105a347cba626e2e9051bb6` |
| `lockscreen` | [kscreenlocker](https://invent.kde.org/plasma/kscreenlocker) | v6.8.4 | `fbed7412bdd57a6232835537848bccad84f77e99` |
| `style` | [breeze](https://invent.kde.org/plasma/breeze) | v6.8.4 | `82a80257d6b756844bcd103827ba253652d172c5` |
| `decoration` | [kdecoration](https://invent.kde.org/plasma/kdecoration) | v6.8.4 | `0f8517ca9e86a4cfadb712ef1b0ce59d82b26c50` |
| `integration` | [plasma-integration](https://invent.kde.org/plasma/plasma-integration) | v6.8.4 | `0414b9fec1cf06729a70618b10c3f723fb19047a` |

The build order is in [`scripts/components`](scripts/components).

## Moving to a new upstream version

1. Import the new tag of each project into a branch, folder by folder, the same way as the first import.
2. Merge that branch into `main` and resolve the conflicts with ChoutesOS changes.
3. Run the CI build before anything is published.
