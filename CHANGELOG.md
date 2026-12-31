# Changelog

## 1.1.0

**See when you can go on**

- Every card now shows when each usage limit resets, like "resets in 33 min". Before, you had to click a card for that.
- When a limit stops an agent, its card says "Back in 33 min", and "Ready again" after the reset.

**Limits for everybody**

- Pawgress no longer needs Orca for the usage limits. It asks Claude Code, Codex and Antigravity's `agy` instead. This starts no chat and uses none of your limits, and Pawgress never sees your login.
- New setting: "Keep limits up to date". It's on by default, and you can turn it off if you don't want Pawgress to ask.

**Fixed**

- After a reset, a card no longer says "100% left" before there is a real number.
- "As of" now shows when a limit was last checked, not when it last changed.
- A card without any limits no longer says "No limits known".

## 1.0.1

- When you click a card in the panel, its last chats no longer show up a moment before there is room for them.
- The window of the disk image has a landscape of its own.

## 1.0.0

The first version.

- Three creatures beside the notch show whether Claude, Codex and Gemini (Antigravity) are working, waiting for you or done, and for how long.
- Several chats at once: a number says how many are working, and a "!" that another one waits for you.
- Point at them for a panel with the names of the chats and what is left of the usage limits.
- Six styles to choose from for each creature: Pixel, Flat, Jelly Glass, Plush, Chalk and Neon.
- Nothing to set up, no permissions and no hooks. Everything is read from files on your Mac.
