# MIOS Studio

Currently prepared for JUCE 7.0.8 which can be downloaded from
https://github.com/juce-framework/JUCE/releases

- MacOS users: unpack it and move it to `~/JUCE` (your home directory)
- Linux users: unpack it and move it to `~/JUCE` (your home directory)
- Windows users: unpack it and move it to `C:\JUCE`

Notes:
- MacOS: we build for MacOS 13 (deployment target in `mios_studio.jucer`).

## Build

`make debug` or `make release` builds the application with Xcode (MacOS) or
make (Linux), `make install` copies the Release build to
`/Applications/MIOS_Studio.app` (MacOS), `make test` tests the headless mode
(see `ci/README.md`), `make help` lists all targets. Windows: use the Visual Studio
solution in `Builds/VisualStudio2017`.

## Dependencies

Here are (possibly incomplete) lists of required packages to build MIOSStudio:

| Distribution | Packages |
|---|---|
| Ubuntu 24.04 | g++ make pkg-config libasound2-dev libcurl4-openssl-dev libfreetype6-dev libx11-dev libxcomposite-dev libxcursor-dev libxext-dev libxinerama-dev libxrandr-dev libxrender-dev |

## Release Packages

The GitHub workflow `.github/workflows/mios_studio_build.yml` builds the
packages for Linux (Ubuntu 24.04 and newer), macOS (Intel and Apple Silicon) and
Windows (64bit). `make packages` (`releases/release.sh`, needs macOS and the
GitHub CLI) starts it for `master`, checks the packages and copies them to
the website folder `~/Sites/ucapps/mios_studio`. `make packages ARGS="--help"`
lists the options.

Windows users need the Microsoft Visual C++ Redistributable 2015-2022 (x64).

## Linux: Application Menu and Dock

The Linux package contains `install_desktop.sh`. It adds MIOS Studio with its
icon to the application menu of the current user (tested with the desktop
entry tools of Ubuntu 24.04):

```sh
./install_desktop.sh              # add or update the menu entry
./install_desktop.sh --uninstall  # remove it again
```

`MIOS_Studio` stays where it is; run the script again after moving the
folder. To pin it to the Ubuntu Dock, start MIOS Studio, right-click on its
icon in the dock and select *Pin to Dash*.

## Command Line and Headless Mode

With `--batch` (or its alias `--headless`) MIOS Studio runs without GUI: it
executes the jobs given on the command line one after another, prints all
messages to stdout/stderr and quits. `--help` lists all options.

```sh
MIOS_Studio --batch --in=MIOS32 --out=MIOS32 --query
MIOS_Studio --batch --upload_hex=project.hex
MIOS_Studio --batch --upload_file=default.ngc --upload_file=default.ngl
MIOS_Studio --batch --terminal="help" --wait=1
```

- Jobs: `--device_id`, `--query`, `--upload_hex`, `--upload_file`, `--send_syx`,
  `--terminal` and `--wait`; they can be combined and repeated, and are executed
  in the given order.
- Exit code: 0 if all jobs succeeded, 1 on errors (unknown option, MIDI port not
  found, file not found, no response from the core, failed upload...). After an
  error the remaining jobs are skipped.
- Without `--in`/`--out` the MIDI ports selected in the last GUI session are used.
- No dialog is opened in batch mode, so it can be used in scripts and CI.

Platform notes:
- MacOS: call the binary inside the app bundle, e.g.
  `MIOS_Studio.app/Contents/MacOS/MIOS_Studio --batch ...`; with `open` the
  output is lost. No Dock icon and no menu bar are shown in batch mode.
- Windows: MIOS Studio is a GUI program, so `cmd` doesn't wait for it. Use
  `start /wait MIOS_Studio.exe --batch ...` (exit code in `%ERRORLEVEL%`). The
  messages go to the console of the calling shell; if started without a console
  (e.g. from the Explorer), an own console window is opened, which waits for
  `<enter>` before it is closed.
- Linux: MIOS Studio still needs an X server. On a machine without display use
  `xvfb-run MIOS_Studio --batch ...`.
