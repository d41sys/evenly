# Evenly

Evenly finds uneven gaps in the windows of any Mac app. Press ⌃⌥L: it measures the window in front of you from its pixels, marks each box that does not sit evenly in the box around it, and lists the gaps.

"Copy for Agent" copies the list and the path of a marked picture, for a coding agent to fix.

## What it finds

- **Uneven gaps**, in red: a chip with 4 points above it and 8 below, or a button with 10 points above and below and 12 at its side. Every side should have the same gap.
- **Suspects**, in orange and hidden at first: gaps that may be meant, and nested corners that do not share a centre.

It sees rounded and square boxes from 14 points on. It does not check text, or the gaps between boxes in a row.

## Build

You need macOS 26 and Swift 6.2, from Xcode or its Command Line Tools.

```sh
sh scripts/certificate.sh   # once: makes a signing certificate in your login keychain
sh scripts/bundle.sh        # builds build/Evenly.app
open build/Evenly.app
```

The certificate is made on your Mac and is trusted for nothing. macOS ties the screen recording permission to it, so the permission outlives a rebuild.

## Permission

Evenly asks for Screen Recording, to take a picture of the windows of the app in front. The pictures are measured on your Mac and are not sent anywhere. "Copy for Agent" saves the marked picture in your temporary folder.

After you turn the permission on in System Settings, reopen Evenly.

## Command line

The same check runs on saved pictures:

```sh
build/Evenly.app/Contents/MacOS/Evenly check [--scale 2] [--all] [--json] picture.png …
```

`--scale` is the number of pixels for each point, 2 unless you say otherwise. `--all` prints the suspects too. `--json` prints exact numbers for a program to read; its `version` goes up when the form changes.

| Exit code | Meaning |
|---|---|
| 0 | No uneven gaps |
| 1 | At least one uneven gap |
| 2 | A wrong argument, or a picture that could not be read |

## Tests

```sh
sh scripts/test.sh
```

`Tests/EvenlyCoreTests/Pictures/answers.json` holds the right answer for each red mark in a set of real pictures: `fault`, `meant` or `falseAlarm`. A change of the detector that loses a fault or adds a mark fails and names it. To add a picture, put it in that folder with its answers. The pictures in `Weft` are pages of the [Weft](https://github.com/d41sys/weft) gallery.

## License

[Apache 2.0](LICENSE)
