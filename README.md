<h1 align="center">Pawgress</h1>

<p align="center">Three small creatures beside the notch of your MacBook, one each for Claude, Codex and Gemini (Antigravity).<br>Look up, and you know who is busy and who finished how long ago.</p>

<p align="center"><img src="docs/notch.webp" width="560" alt="Beside the notch, Claude types on a laptop, Codex smiles above 2m, and Gemini sleeps above 1h"></p>

<p align="center"><b><a href="https://github.com/Leolty/pawgress/releases/latest/download/Pawgress.dmg">Download for Mac</a></b><br>Free, for macOS 14 or later, Apple silicon and Intel.</p>

| The creature | means that the agent |
| --- | --- |
| types on its laptop | is working in at least one chat |
| hops and waves, with a yellow "!" | waits for your answer |
| jumps for joy, then smiles | finished less than 5 minutes ago |
| looks around | finished less than 30 minutes ago |
| sleeps | finished less than 3 hours ago |
| sleeps, and has faded | finished longer ago |
| has crosses for eyes, and a gray logo | was stopped by an error or a usage limit |

The time since it finished is below it. With several chats at once, a small number says how many are working, and a yellow "!" that another one waits for you. When one of them is done, the creature jumps and goes back to work. They stay inside the menu bar, and clicks go through them.

## Point at them for more

<p align="center"><img src="docs/panel.webp" width="560" alt="The open panel, with a card for each creature: Working 12 min, Done 2 min ago, Done 1 h ago"></p>

The panel says which chat it is and what is left of the usage limits. Click a creature for its last chats and when its limits start over. The three buttons check again, keep the panel open, and open the settings.

## Choose how they look

<p align="center"><img src="docs/styles.webp" width="560" alt="The creatures at work in all six styles: Pixel, Flat, Jelly Glass, Plush, Chalk and Neon"></p>

Each creature can have its own style. You also decide on which side of the notch it stands, how much the panel says, how lively everything is, and whether there are sounds.

## Installing

1. Open [Pawgress.dmg](https://github.com/Leolty/pawgress/releases/latest/download/Pawgress.dmg) and drag Pawgress into your Applications folder.
2. Open Pawgress. The first time, macOS says that it can't check the app. Click **Done**.
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. This is only needed once.

macOS asks because the app isn't notarized, which takes a paid membership at Apple. [Apple explains the steps](https://support.apple.com/102445). You can also [build it yourself](#building).

There is nothing to set up. To find the settings again, open Pawgress a second time. To quit, use the button at the bottom of the settings.

## Light and private

Pawgress only looks. It cannot control an agent, asks for no permissions and never goes online. Every picture is drawn in advance and macOS plays them, so on an M1 Pro it needs less than half a percent of one processor core and about 20 MB of memory.

## Where it looks

It needs no hooks, and works the same whether a chat is in Orca, a terminal or the agent's own app. Everything is read from files on your Mac, and no login is touched.

| Agent | State and time | Usage limits |
| --- | --- | --- |
| Claude | `~/.claude/sessions`, and the end of the chats in `~/.claude/projects` | the last ones noted in `~/.claude.json` |
| Codex | the databases in `~/.codex` | the end of the chats in `~/.codex/sessions` |
| Gemini | the chats in `~/.gemini/antigravity`, `~/.gemini/antigravity-cli` and Orca's `agy-sessions` | only from Orca |

If you use Orca, it also keeps the limits of all three in `orca-usage-readings.json`, and the newest number wins. The ones of Gemini are nowhere else, so they only change while Orca runs.

None of these files are documented, so an update of an agent can break its creature. `swift run pawshot status` prints what Pawgress sees.

## Building

You need macOS 14 or later and the Command Line Tools with Swift 6.

```sh
scripts/build.sh          # makes build/Pawgress.app
scripts/test.sh           # runs the tests
```

## Changing a creature

The app only shows the finished pictures in `Art/Pictures`, so nothing has to be drawn while it runs. `scripts/draw.py` makes them in about a minute, and needs Python with NumPy, SciPy and Pillow. `scripts/draw.py pixel` only draws that style.

| File in `Art` | What it decides |
| --- | --- |
| [`creatures.py`](Art/creatures.py) | how the creatures are built, what they hold and how they move |
| [`marks.py`](Art/marks.py) | eyes, mouths and logos |
| [`styles.py`](Art/styles.py) | what the smooth styles look like |
| [`brushes.py`](Art/brushes.py) | how a shape becomes dots or smooth layers |

To use your own drawings instead, replace a sheet. Each one has 12 by 8 pictures with an empty edge, in the order at the top of `creatures.py`. Pixel has one sheet per creature, with 54 by 62 dots for each picture. The other styles also have one that is twice as large, for the panel.

## License

[MIT](LICENSE). The drawings were made for this app. The creature of Claude follows the one in Claude Code, and the small logos stand for Claude, Codex and Antigravity. Those names and logos belong to their owners, who have nothing to do with this app, and the license does not cover them.
