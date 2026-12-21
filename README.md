# MIOS32

MIOS32 is the 32-bit operating system and application framework of the
[MIDIbox](https://www.ucapps.de) platform: DIY MIDI controllers, sequencers
and synthesizers built from modular hardware (MBHP_CORE_STM32F4,
MBHP_CORE_LPC17 and others).

This repository contains the operating system, drivers, modules and many
MIDIbox applications.

## Getting started

How to clone the repository, install the toolchain and build an application
is described in [MIOS32 C Interface](https://www.ucapps.de/mios32_c.html),
chapter [The MIOS32 Repository](https://www.ucapps.de/mios32_c.html#repository).
In short: source the `source_me_<board>` file of your core module, then run
`make` in the folder of an application. Most applications describe their
details in a README.md in their folder.

## Contributing

Contributions are welcome:

- **Pull requests** with fixes and extensions of existing applications,
  drivers and modules.
- **Separate repositories** with new applications built on MIOS32: they stay
  under your ownership and maintenance.

Not every contribution can be reviewed and integrated into this repository in
a timely manner. In the meantime the page
[Beyond the Repo](https://www.ucapps.de/beyond_the_repo.html) lists them, so
that other MIDIbox users can find and try them. It also explains when to fork
this repository and when a separate repository is the better choice.

To get listed, open an issue with the
[Beyond the Repo issue template](https://github.com/midibox/mios32/issues/new?template=beyond_the_repo.yml).

Questions and discussions: [MIDIbox Forum](https://forum.midibox.org).

AI coding assistants (Claude Code, GitHub Copilot) are supported, see
[README_AI.md](README_AI.md).
