# Contributing

Bug reports, ideas and pull requests are welcome. Most bugs will come from an agent that changed its files, so the version of the agent is the most useful thing in a report.

## What it should stay

- **One look is enough.** Is it working, and if not, since when? Everything else can wait for the panel.
- **It only looks.** No hooks, no control over an agent, no logins, no network.
- **It is light.** Nothing is drawn while the app runs. Pictures are made in advance, and the window server plays them.

## Trying it out

You need macOS 14 or later and the Command Line Tools with Swift 6. There are no dependencies.

```sh
scripts/test.sh                  # runs the tests
scripts/build.sh                 # makes build/Pawgress.app. Quit the installed one before you open it
swift run pawshot status         # prints what Pawgress sees. This has the names of your chats in it
swift run pawshot notch a.png working+waiting,cheering,asleep     # draws the notch and the panel without running the app
```

| Folder | What it is |
| --- | --- |
| [`Sources/PawgressCore`](Sources/PawgressCore) | Finds out what the agents are doing. One reader for each of them, and `Watcher` asks all three. |
| [`Sources/PawgressArt`](Sources/PawgressArt) | The view at the notch, its panel, and the preferences. |
| [`Sources/Pawgress`](Sources/Pawgress) | The app: its window, the pointer, the settings. |
| [`Sources/pawshot`](Sources/pawshot) | The tool for development. |
| [`Art`](Art) | The creatures, as code, and the pictures that come out of it. |
| [`docs`](docs) | The [web page](https://leoii22.com/pawgress/). `python3 -m http.server -d docs` shows it on your Mac. |

## Changing a creature

`scripts/draw.py` draws all pictures in about a minute, and `scripts/draw.py pixel` only that style. It needs Python with NumPy, SciPy and Pillow.

| File in `Art` | What it decides |
| --- | --- |
| [`creatures.py`](Art/creatures.py) | how the creatures are built, what they hold and how they move |
| [`marks.py`](Art/marks.py) | eyes, mouths and logos |
| [`styles.py`](Art/styles.py) | what the smooth styles look like |
| [`brushes.py`](Art/brushes.py) | how a shape becomes dots or smooth layers |

To use your own drawings instead, replace a sheet in `Art/Pictures`. Each one has 12 by 8 pictures with an empty edge, in the order at the top of `creatures.py`. Pixel has one sheet per creature, with 54 by 62 dots for each picture. The other styles also have one that is twice as large, for the panel.

`scripts/pictures.py` makes the pictures of the README and the page. It also needs Node 22 and Google Chrome. The film shows the app's own animations, played off-screen.

## Releasing

1. Put the new number into `VERSION`, and what is new into `CHANGELOG.md`.
2. Push a tag such as `v1.0.1`. GitHub runs the tests, builds the disk image and publishes it with that part of the changelog.
