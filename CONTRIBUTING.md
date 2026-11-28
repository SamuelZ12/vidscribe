# Contributing

Issues and pull requests are welcome. Issues labeled [`good first issue`](https://github.com/SamuelZ12/vidscribe/labels/good%20first%20issue) are a good place to start.

## Reporting a bug

Include the command you ran, your Mac's chip and memory, your macOS version, and everything vidscribe printed to stderr. If the input is public, link it.

## Making a change

You need an Apple Silicon Mac. Clone the repo and run `./install.sh`. It links `bin/vidscribe` into `~/.local/bin`, so your edits take effect right away.

The whole tool is one Bash script, `bin/vidscribe`. Before opening a PR, run:

```sh
tests/silent-video.sh
```

It takes about a second, needs only `ffmpeg`, and exits 0 when it passes. If you changed how speech is transcribed, also run vidscribe on a real video or two and say in the PR what you checked.

Use [Conventional Commits](https://www.conventionalcommits.org) (`fix: ...`, `docs: ...`) and keep each PR to one change.

## Changing a default

Open an issue first for a new default model, language handling, output format, or flag. Default changes are decided by measurement: [docs/measurements.md](docs/measurements.md) shows how earlier checks were run, and [docs/decisions/](docs/decisions/) records why each default is what it is, including ideas that were tried and not built. vidscribe stays local, with no hosted models or API keys ([ADR-0001](docs/decisions/0001-local-only.md)).

Measurements on hardware not yet tested are useful too, especially Macs with less than 16 GB of memory.
