<p align="center">
  <a href="https://leoii22.com/pawgress/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/pictures/banner-dark.webp">
      <img src="docs/pictures/banner.webp" width="880" alt="The name Pawgress in a landscape made of pixels. Three creatures sit on top of the letters: an orange block, a blue cloud with a screen for a face, and a small rainbow. They type on laptops. One jumps when it is done, one waves with an exclamation mark, and one falls asleep.">
    </picture>
  </a>
</p>

<h3 align="center">Look up. You’ll know.</h3>

<p align="center">Three small creatures live beside your MacBook’s notch. They show whether Claude, Codex<br>and Gemini are working, waiting for you or done, and for how long.</p>

<p align="center">
  <a href="https://github.com/Leolty/pawgress/releases/latest/download/Pawgress.dmg"><img src="docs/pictures/download.png" width="256" alt="Download for Mac"></a>
  <a href="https://leoii22.com/pawgress/"><img src="docs/pictures/play.png" width="256" alt="Try it on the page"></a>
</p>

<p align="center">Free, for macOS 14 or later, Apple silicon and Intel.<br>On the page, the creatures live in the notch of your browser. Nothing to install.</p>

<p align="center">
  <a href="https://github.com/Leolty/pawgress/releases/latest"><img src="https://img.shields.io/github/v/release/Leolty/pawgress?label=release&style=flat-square&labelColor=1a1834&color=ffb27d" alt="Latest release"></a>
  <a href="https://github.com/Leolty/pawgress/actions/workflows/test.yml"><img src="https://img.shields.io/github/actions/workflow/status/Leolty/pawgress/test.yml?branch=main&label=tests&style=flat-square&labelColor=1a1834" alt="Tests"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-ffb27d?style=flat-square&labelColor=1a1834" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/built_by-Claude_Opus_5.6-ffb27d?style=flat-square&labelColor=1a1834" alt="Built by Claude Opus 5.6">
</p>

You give three agents something to do and go back to your own work. Then you wonder: is it done yet? Since when? So you open a window to check, and then another one.

**With Pawgress, you look up.** No window, no click, nothing to read.

<p align="center"><img src="docs/pictures/film.webp" width="720" alt="The top of a Mac’s screen. Beside the notch, Codex stops typing and jumps. The pointer moves to the notch, and it grows into a panel with a card for each creature. A click on Codex shows its last chats."></p>

## What they do

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/pictures/working.webp" width="156" alt=""><br><b>Types</b><br>is working in at least one chat</td>
    <td align="center" width="25%"><img src="docs/pictures/waiting.webp" width="156" alt=""><br><b>Waves</b><br>waits for your answer</td>
    <td align="center" width="25%"><img src="docs/pictures/done.webp" width="156" alt=""><br><b>Jumps, then smiles</b><br>has just finished</td>
    <td align="center" width="25%"><img src="docs/pictures/resting.webp" width="156" alt=""><br><b>Looks around</b><br>finished more than 5 minutes ago</td>
  </tr>
  <tr>
    <td align="center" width="25%"><img src="docs/pictures/asleep.webp" width="156" alt=""><br><b>Sleeps</b><br>finished more than half an hour ago</td>
    <td align="center" width="25%"><img src="docs/pictures/faded.webp" width="156" alt=""><br><b>Fades</b><br>finished more than 3 hours ago</td>
    <td align="center" width="25%"><img src="docs/pictures/stopped.webp" width="156" alt=""><br><b>Sees stars</b><br>was stopped by an error or a usage limit</td>
    <td align="center"><b><code>2m</code></b><br><br>Below each one is the time since it finished</td>
  </tr>
</table>

**Several chats at once?** The creature types as long as one of them is working. A small number says how many are, and a yellow **!** that another one waits for you. When one is done, it jumps and goes back to work.

**Point at the notch** for the names of the chats, what is left of your usage limits and when they reset. Click a card for the last chats of that agent and the exact times. The pin keeps the panel open.

## Make it yours

<p align="center"><img src="docs/pictures/styles.webp" width="720" alt="Claude, Codex and Gemini at work in six styles: Pixel, Flat, Jelly Glass, Plush, Chalk and Neon"></p>

<table>
  <tr>
    <td width="54%"><img src="docs/pictures/settings.webp" width="440" alt="The settings. At the top a small notch shows every change right away. Below it, each creature has a place and six styles to choose from."></td>
    <td>
      <b>The creatures:</b> six styles, and each one can wear its own. They stand left or right of the notch, in any order, or stay hidden.<br><br>
      <b>The panel:</b> compact, standard or everything, with or without names and limits.<br><br>
      <b>The mood:</b> lively, calm or quite still, and a sound when somebody is done or needs you.<br><br>
      <b>The rest:</b> open at login, and stay out of full-screen apps.
    </td>
  </tr>
</table>

## Installing

1. Open [Pawgress.dmg](https://github.com/Leolty/pawgress/releases/latest/download/Pawgress.dmg) and drag Pawgress into your Applications folder.
2. Open Pawgress. The first time, macOS says that it can’t check the app. Click **Done**.
3. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You only need to do this once.

macOS asks because Pawgress isn’t notarized by Apple, which requires a paid developer membership. [Apple explains the steps here](https://support.apple.com/102445). If you would rather not override the check, you can [build the app yourself](#building). GitHub builds every release from the source code in this repository.

There is nothing to set up. The app has no icon in the Dock or the menu bar. To get back to the settings, open Pawgress again or click the gear in the panel. The button to quit is at the bottom of the settings.

## Light and private

- **It only looks.** Pawgress can’t control an agent. It needs no hooks, asks for no permissions and never goes online itself.
- **It’s light.** Every picture is drawn in advance, and macOS plays them. On an M1 Pro that takes less than half a percent of one processor core, and about 20 MB of memory.
- **It stays out of the way.** The creatures live in the menu bar, and clicks go through them. On a Mac without a notch, they stand in the middle of the menu bar.

## Where it looks

It needs no hooks, and works the same whether a chat is in a terminal, in the agent's own app or in an app like Orca. It shows the agents on this Mac, not the ones on a server. Everything is read from files on your Mac, except for the current limits.

| Agent | State and time | Usage limits |
| --- | --- | --- |
| Claude | `~/.claude/sessions`, and the end of the chats in `~/.claude/projects` | `~/.claude.json`, and Claude Code's `/usage` |
| Codex | the databases in `~/.codex` | the end of the chats in `~/.codex/sessions`, and `codex app-server` |
| Gemini | the chats in `~/.gemini/antigravity`, `~/.gemini/antigravity-cli` and Orca's `agy-sessions` | `agy usage` |

For the current limits, Pawgress asks the agents' own programs, which are signed in already. It never sees a login. Asking starts no chat and uses none of your limits, and it happens at most every 5 minutes, when you open the panel or after an agent has worked. The refresh button asks sooner. You can turn it off in the settings. The limits of Gemini need `agy`, the command line program of Antigravity.

Most of this is not documented, so an update of an agent can break its creature. If that happens, [tell me](https://github.com/Leolty/pawgress/issues/new/choose). `swift run pawshot status` prints what Pawgress sees, and `swift run pawshot ask` asks for the limits.

## Building

You need macOS 14 or later and Swift 6. The Command Line Tools are enough; Xcode is not required.

```sh
git clone https://github.com/Leolty/pawgress.git
cd pawgress
scripts/build.sh          # makes build/Pawgress.app
scripts/test.sh           # runs the tests
```

The creatures are code, too: [Contributing](CONTRIBUTING.md) shows how to change one, or how to use your own drawings. Bug reports, ideas and new styles are welcome.

## Credits

Built by [Claude Opus 5.6](https://www.anthropic.com/claude-opus-5-6-and-sonnet-5-6), directed by [Leolty](https://github.com/Leolty).

The code and the drawings are available under the [MIT License](LICENSE). Claude’s creature follows the one in Claude Code, and the small logos stand for Claude, Codex and Antigravity. Those names and logos belong to their owners, who have nothing to do with this app, and the license does not cover them. The page uses the font [Jersey 10](https://github.com/scfried/soft-type-jersey) under the [Open Font License](docs/page/OFL.txt).
