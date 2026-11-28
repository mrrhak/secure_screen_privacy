# pub.dev screenshots: design sources

The images in `doc/screenshots/` (listed under `screenshots:` in
`pubspec.yaml`, and used in the README) are rendered from these HTML pages.

| Page | Output | Size |
| --- | --- | --- |
| `01_cover.html` | `01_cover.png` (pub.dev thumbnail) | 800x800 |
| `02_capture.html` | `02_capture.png` | 1600x1000 |
| `03_app_switcher.html` | `03_app_switcher.png` | 1600x1000 |
| `04_events.html` | `04_events.png` | 1600x1000 |
| `05_quick_start.html` | `05_quick_start.png` | 1600x1000 |

- `common.css`: colors, fonts and shared layout.
- `common.js`: the logo, iOS/Android badges, icons and the sample app screen.
- `assets/`: real iOS App Switcher captures used by `03_app_switcher.html`.

## Edit

Open a page in Chrome to preview it, change the HTML or CSS, and reload.
Use only real public API names from `lib/`, and keep the iOS vs Android
details in line with the README's Platform support section.

## Render

```sh
design/screenshots/render.sh                  # all five
design/screenshots/render.sh 03_app_switcher  # just one
```

It needs Google Chrome or Chromium (set `CHROME=/path/to/chrome` if it isn't
found) and writes straight into `doc/screenshots/` at the sizes above. Keep
each PNG well under pub.dev's 4 MB limit, then check with
`flutter pub publish --dry-run`.

This folder is in `.pubignore`, so it never ships in the package.
