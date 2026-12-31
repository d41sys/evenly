# Evenly

Evenly finds uneven gaps in the windows of any Mac app. Press ⌃⌥L: it measures the window in front of you from its pixels, marks each box that does not sit evenly in the box around it, and lists the gaps.

"Copy for Agent" copies the list and the path of a marked picture, for a coding agent to fix.

## What it finds

- **Uneven gaps**, in red: a chip with 4 points above it and 8 below, or a button with 10 points above and below and 12 at its side. Every side should have the same gap.
- **Suspects**, in orange and hidden at first: gaps that may be meant, and nested corners that do not share a centre, and one gap in a row or a column that is not like the others.

It sees rounded and square boxes from 14 points on. It does not check text.

## Build

You need macOS 26 and Swift 6.2, from Xcode or its Command Line Tools.

```sh
sh scripts/certificate.sh   # once: makes a signing certificate in your login keychain
sh scripts/bundle.sh        # builds build/Evenly.app
open build/Evenly.app
```

The certificate is made on your Mac and is trusted for nothing. macOS ties the screen recording permission to it, so the permission outlives a rebuild.

## Gaps that are meant

Some gaps are uneven on purpose, or are not yours to change, such as those of a system control. Point at a row and press Ignore. The gap stays away as long as its box and its measurements are the same, and comes back when one changes by more than half a point. "Ignored" at the end of the list shows them again, each with Restore.

The list is `~/Library/Application Support/Evenly/ignored.json`, by app. A project can keep a copy for `--ignore`.

## Permission

Evenly asks for Screen Recording, to take a picture of the windows of the app in front. The pictures are measured on your Mac and are not sent anywhere. "Copy for Agent" saves the marked picture and the numbers in your temporary folder.

After you turn the permission on in System Settings, reopen Evenly.

## Command line

The same check runs on saved pictures and on an app that is open:

```sh
cd build/Evenly.app/Contents/MacOS
./Evenly check --scale 2 picture.png …
./Evenly check --app Safari
```

| Option | What it does |
|---|---|
| `--app` | Measures the front window of an app, by its name, bundle identifier or process id |
| `--scale` | The pixels for each point in a saved picture: 2 for Retina, 1 for other screens. A Retina screenshot made by macOS says it itself |
| `--all` | Prints the suspects too |
| `--json` | Prints everything that was found, with exact numbers, for a program to read. `boxes` is how many boxes were measured. Its `version` goes up when an older reader would misunderstand it |
| `--against` | Compares with an earlier `--json` file |
| `--ignore` | Leaves out what is on a list of gaps that are meant, and counts them |

To prove a fix, save a scan, make the fix, and compare:

```sh
./Evenly check --app MyApp --json > before.json
./Evenly check --app MyApp --against before.json
```

Each earlier fault is `fixed`, `still there` or `not seen`, and what a fix broke is `new`. `fixed` means that the same box was found again and is even. Measure the same page, scrolled to the same place: rows with the same words cannot be told apart. "Copy for Agent" puts this command in the text.

With `--app` it measures until the boxes stand still, for three seconds at most. If they go on moving, it prints what it saw last and ends with 2.

With `--app` macOS asks for the Screen Recording permission of your terminal, not of Evenly.

| Exit code | Meaning |
|---|---|
| 0 | No uneven gaps. With `--against`: all are fixed and none is new |
| 1 | At least one uneven gap. With `--against`: one is still there, new or not seen |
| 2 | A wrong argument, or something that could not be measured, such as a picture without a box near the edge of another |

## Tests

```sh
sh scripts/test.sh
```

`Tests/EvenlyCoreTests/Pictures/answers.json` holds the right answer for each red mark in a set of real pictures: `fault`, `meant` or `falseAlarm`. A change of the detector that loses a fault or adds a mark fails and names it. To add a picture, put it in that folder with its answers. The pictures in `Weft` are pages of the [Weft](https://github.com/d41sys/weft) gallery.

## License

[Apache 2.0](LICENSE)
