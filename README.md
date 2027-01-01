# Evenly

Evenly finds uneven gaps in the windows of any Mac app. Press ⌃⌥L: it measures the window in front of you from its pixels, marks each box that does not sit evenly in the box around it, and lists the gaps.

While the list is open, hold ⌥ and point at any box to see how far it is from the boxes beside it and from its frame. Point at a mark to find its row, or at a row to find its mark. Press ⌃⌥L again, or the button at the top of the list, to measure again: it says what was fixed and what is new.

"Copy for Agent" copies the list and the path of a marked picture, for a coding agent to fix.

It can also check a coding agent by itself, [each time the agent is about to stop](#with-an-agent):

![Claude Code adds a second line of text to each row of a list. Evenly measures the window and finds 7.5 points above and below each button, and 6 at its right. The agent changes the padding, and Evenly finds no uneven gaps.](docs/agent-loop.gif)

This is a real run on a small demo app. The waits are cut and some of the text is left out.

## What it finds

- **Uneven gaps**, in red: a chip with 4 points above it and 8 below, or a button with 9 points above and below and 13 at its side. Every side should have the same gap.
- **Suspects**, in orange and hidden at first: gaps that may be meant, and nested corners that do not share a centre, and one gap in a row or a column that is not like the others.

It sees rounded and square boxes from 14 points on. It does not check text.

## Build

You need macOS 26 and Swift 6.2, from Xcode or its Command Line Tools.

```sh
sh scripts/certificate.sh   # once: makes a signing certificate in your login keychain
sh scripts/bundle.sh        # builds build/Evenly.app
open build/Evenly.app
```

To run `evenly` in any folder, link it into one that is in your `PATH`. A rebuild keeps the link.

```sh
sudo mkdir -p /usr/local/bin
sudo ln -s "$PWD/build/Evenly.app/Contents/MacOS/Evenly" /usr/local/bin/evenly
```

Without the link, type the whole path of the program in place of `evenly`.

The certificate is made on your Mac and is trusted for nothing. macOS ties the screen recording permission to it, so the permission outlives a rebuild.

## Gaps that are meant

Some gaps are uneven on purpose, or are not yours to change, such as those of a system control. Point at a row and press Ignore. The gap stays away as long as its box and its measurements are the same, and comes back when one changes by more than half a point. "Ignored" at the end of the list shows them again, each with Restore and a field for the reason. `evenly check --ignore` prints the reasons, and names an entry whose box was fixed.

The list is `~/Library/Application Support/Evenly/ignored.json`, by app. A project can keep a copy for `--ignore`.

## Permission

Evenly asks for Screen Recording, to take a picture of the windows of the app in front. The pictures are measured on your Mac and are not sent anywhere. "Copy for Agent" saves the marked pictures and the numbers in your temporary folder.

After you turn the permission on in System Settings, reopen Evenly.

## With an agent

Evenly can check the work of Claude Code each time it is about to stop. In the folder of your app, run:

```sh
evenly init --app MyApp
```

From then on, when the code of the interface was changed, Evenly measures the window of the app. If a gap is uneven, the agent is told which one and goes on. After four tries it may stop, and you are told what is left.

- **It measures only what has the change.** When the app was built before the last change, or opened before the last build, the agent is told to build it or to open it again.
- **It measures only the page in sight.** The message to you names the window and how many boxes were measured.
- **It says when it could not measure**, as when the app is closed, is in another Space or the terminal has no Screen Recording permission. The agent is not kept then.

To start with an app that has uneven gaps already, open each page and run `evenly accept` in the folder. It writes the page to `.evenly/accepted.json`, and from then on only a new gap, or one that got worse, keeps the agent. A page that was never accepted is measured and named, and does not keep the agent. The file has the words that Evenly read from the window, so look at it before you share it.

`init` adds a hook to `.claude/settings.json`, a few lines to `AGENTS.md`, and `.evenly/config.json`. What these files had stays. `init --remove` takes all of it out. The settings are:

| Key | What it does |
|---|---|
| `app` | The app to measure, by its name or its bundle identifier |
| `files` | Which files draw the interface, such as `["Sources/App/*.swift"]`. A star stands for any path. Without it, every Swift, web, Dart, QML and Rust interface file that is not a test |
| `build` | `false` for an app that shows a change without a build, as with hot reload. Evenly then cannot tell an old app from a new one |
| `steps` | The gaps that your design uses, in points, such as `[4, 8, 12, 16]`. An even gap between a box and its frame that is none of them is a suspect: it is printed by `check --all` and named in the message to you, and keeps no agent. A gap is right with the line of the frame or without it, so with 8 and a line of 1, 9 is right too. Gaps over 16 and gaps between boxes of a row are not checked |

## Command line

The same check runs on saved pictures and on an app that is open:

```sh
evenly check --scale 2 picture.png …
evenly check --app Safari
```

| Option | What it does |
|---|---|
| `--app` | Measures the front window of an app, by its name, bundle identifier or process id |
| `--scale` | The pixels for each point in a saved picture: 2 for Retina, 1 for other screens. A Retina screenshot made by macOS says it itself |
| `--all` | Prints the suspects too |
| `--json` | Prints everything that was found, with exact numbers, for a program to read. `boxes` is how many boxes were measured. Its `version` goes up when an older reader would misunderstand it |
| `--against` | Compares with an earlier `--json` file |
| `--accepted` | Counts only what is new or worse than in the file of `evenly accept` |
| `--ignore` | Leaves out what is on a list of gaps that are meant, and counts them |

To prove a fix, save a scan, make the fix, and compare:

```sh
evenly check --app MyApp --json > before.json
evenly check --app MyApp --against before.json
```

Each earlier fault is `fixed`, `still there` or `not seen`, and what a fix broke is `new`. `fixed` means that the same box was found again and is even. Measure the same page, scrolled to the same place: rows with the same words cannot be told apart. "Copy for Agent" puts this command in the text.

With `--app` it measures until the boxes stand still, for three seconds at most. If they go on moving, it prints what it saw last and ends with 2.

With `--app` macOS asks for the Screen Recording permission of your terminal, not of Evenly.

| Exit code | Meaning |
|---|---|
| 0 | No uneven gaps. With `--against`: all are fixed and none is new. With `--accepted`: none is new or worse |
| 1 | At least one uneven gap. With `--against`: one is still there, new or not seen. With `--accepted`: one is new or worse |
| 2 | A wrong argument, or something that could not be measured, such as a picture without a box near the edge of another |

## Tests

```sh
sh scripts/test.sh
```

`Tests/EvenlyCoreTests/Pictures/answers.json` holds the right answer for each red mark in a set of real pictures: `fault`, `meant` or `falseAlarm`. A change of the detector that loses a fault or adds a mark fails and names it. To add a picture, put it in that folder with its answers. The pictures in `Weft` are pages of the [Weft](https://github.com/d41sys/weft) gallery.

## License

[Apache 2.0](LICENSE)
