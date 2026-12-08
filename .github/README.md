# Unison+mcrotk:<br>a fork of the file synchronizer with a clear text interface

[![License: GPL-3.0](https://badgen.net/github/license/mcrotk/unison)](../LICENSE) [![Version](https://badgen.net/github/tag/mcrotk/unison?label=version)](https://github.com/mcrotk/unison/tags)

This is a fork of [Unison](https://github.com/bcpierce00/unison), the file synchronizer, whose text interface shows clearly which root is which and fits long file paths to the terminal. It's based on release 2.54.0 and changes nothing else, so synchronization itself works exactly as in Unison 2.54.0. Its version, `2.54.0+mcrotk`, marks it as this fork's build. The fork isn't affiliated with the Unison project, whose own README is [in the main Unison repository](https://github.com/bcpierce00/unison#readme).

[Purpose](#purpose) · [Features](#features) · [Requirements](#requirements) · [Installation](#installation) · [Usage](#usage) · [Development](#development) · [License](#license)

## Purpose

Unison's text interface often makes it hard to tell which root is which. Above its list of changes, it labels each root with at most 12 characters, cutting any longer label short with "..." after only its first 9 characters. That's rarely enough to recognize a root, let alone to tell the two apart and so see which way each change's arrow points. The fork fixes this, along with two smaller problems in the same display:

- Each label starts above its column, but a label can be up to 12 characters wide and the status columns only 8, so a full-length first label reaches over the arrows and a full-length second label ends above the first character of the file paths.
- A long file path makes its row wrap onto multiple lines.

[Unison issue #396](https://github.com/bcpierce00/unison/issues/396), about the truncated labels, has been open since 2020.

## Features

The fork makes three changes to the text interface:

- Each root's label shows the part of its path that tells the two roots apart, with that root's statuses in a column directly beneath it.
- The two labels are underlined.
- A row whose file path would make it wider than the terminal shows the path shortened to fit.

The sections below describe each change, with examples of how Unison 2.54.0 and the fork display the same changes.

### Root labels that tell the roots apart

Each label now starts with the first folder where the two roots differ, then shows "..." for any folders it leaves out, then the folders the two roots have in common at the end. When that first differing folder is directly inside your home folder, the labels start with `~/` in place of the home folder's path. Labels are at most 40 characters long, and when one would be longer, the common ending is shortened first. Each root's status (such as "changed" or "new file") sits in a column directly under that root's label, with the arrow between the two columns, so the layout lines up however long the labels are.

#### Vaults whose names differ near the end

Two Cryptomator vaults mounted at `~/Cryptomator-desktop` and `~/Cryptomator-laptop` have names that only differ after their first 12 characters. When their `sports` folders are synchronized, Unison 2.54.0 shows the same label for both roots:

<pre>
Cryptomat...   Cryptomat...
changed  &lt;-?-&gt; changed    roster.md  []
         &lt;---- changed    2026/scores.csv  [f]
         &lt;---- new file   notes.md  [f]
changed  ----&gt;            schedule.txt  [f]
</pre>

The fork shows the same changes like this:

<pre>
<ins>~/Cryptomator-desktop/sports</ins>         <ins>~/Cryptomator-laptop/sports</ins>
                     changed  &lt;-?-&gt;  changed                       roster.md  []
                              &lt;----  changed                       2026/scores.csv  [f]
                              &lt;----  new file                      notes.md  [f]
                     changed  ----&gt;                                schedule.txt  [f]
</pre>

#### A dotfiles folder and its installed copy

This example synchronizes `~/Dropbox/dotfiles/.config/nvim` with `~/.config/nvim`, for a user whose home folder is `/Users/me` on macOS. Unison 2.54.0 shows these labels:

<pre>
dotfiles/...   me/.confi...
changed  ----&gt;            init.lua  [f]
         &lt;---- changed    lua/plugins.lua  [f]
</pre>

The fork leaves out the folders in between and keeps the ending the two roots share:

<pre>
<ins>~/Dropbox/.../.config/nvim</ins>         <ins>~/.config/nvim</ins>
                   changed  ----&gt;                   init.lua  [f]
                            &lt;----  changed          lua/plugins.lua  [f]
</pre>

#### Roots given through symbolic links

The ending the two roots share is counted on the roots as you give them, before symbolic links are resolved. Suppose that `~/docs-desktop` and `~/docs-laptop` are links to the two vaults' `Documents` folders, and that the roots are given as `~/docs-desktop/notes` and `~/docs-laptop/notes` on the command line. Unison 2.54.0 resolves the links, and again shows the same label for both roots:

<pre>
Cryptomat...   Cryptomat...
changed  ----&gt;            ideas.md  [f]
</pre>

The fork names the vaults, which is where the roots differ, and leaves out the `Documents` folder that only the links lead into:

<pre>
<ins>~/Cryptomator-desktop/.../notes</ins>         <ins>~/Cryptomator-laptop/.../notes</ins>
                        changed  ----&gt;                                   ideas.md  [f]
</pre>

### Underlined labels

The fork underlines the two labels across the full width of their columns, as shown in the examples above. The underline follows the same rules as Unison's colors, so it's left out when the output isn't going to a terminal, when the `NO_COLOR` environment variable is set, or when `-color false` is given.

### Long paths shortened to fit the terminal

When a row would be wider than the terminal, its path is shortened to fit. The folders between the first one and the last ones are left out first, shown as "...", always keeping the file and the folder it's in. If that isn't enough, the middles of the longest names are cut out, shown as "…", which keeps the beginning and end of each name and so a file's extension. If you then ask for the item's details with the `x` command at the prompt, the full path is shown above them. A row is left to wrap when fewer than 25 columns would remain for its path, since a path cut down that far says little.

In a terminal 100 columns wide, synchronizing `~/Movies` with a copy in `~/Dropbox/Movies`, Unison 2.54.0 shows a change to a deeply nested file on a row too long for the terminal, which wraps onto a second line:

<pre>
me/Movies      Dropbox/M...
changed  ----&gt;            baseball/2026/spring-season/2026-04-25 Giants at Padres (Petco Park)/full-
game-recording-broadcast-angle.mp4  [f]
</pre>

The fork shortens the path so that the row fits:

<pre>
<ins>~/Movies</ins>         <ins>~/Dropbox/Movies</ins>
 changed  ----&gt;                     baseball/.../2026-04-25…etco Park)/full-game-…-angle.mp4  [f]
</pre>

Paths are only shortened when the fork knows the terminal's width, which it reads from the `COLUMNS` environment variable (see [Usage](#usage)). Without it, the fork shows the whole path, and long rows wrap as they do in Unison 2.54.0.

## Requirements

Building the fork needs the same tools as building Unison: a C compiler, OCaml 4.08 or later, and the `make` program. Unison's [INSTALL.md](../INSTALL.md) describes them in more detail, including for Windows.

On macOS, the C compiler and `make` come from Apple's Command Line Tools for Xcode, which `xcode-select --install` sets up. Homebrew requires them too, so anyone who uses Homebrew already has them. OCaml can then be installed with `brew install ocaml` from Homebrew.

On Linux, a C compiler and `make` usually come in a single package, such as `build-essential` on Debian and Ubuntu. OCaml is available from most distributions' package managers, or through opam, OCaml's own package manager.

## Installation

The fork can be installed in three ways, all of which build it from source: with Homebrew, with the fork's setup script, or by hand.

### Homebrew

With Homebrew, one command builds and installs the fork from its own tap, [mcrotk/homebrew-unison](https://github.com/mcrotk/homebrew-unison), installing OCaml for the build if it isn't there already:

```sh
brew install mcrotk/unison/unison-mcrotk
```

The fork installs a program called `unison`, so it can't be active at the same time as Homebrew's own `unison` formula. If that one is installed, Homebrew stops and asks you to first uninstall it with `brew uninstall unison`, or deactivate it with `brew unlink unison` while keeping it installed. Later versions of the fork arrive through the usual `brew upgrade` command.

### Setup script

Cloning the repository checks out the `mcrotk` branch, which holds the fork's changes on top of Unison 2.54.0, and the setup script in that branch does the rest:

```sh
git clone https://github.com/mcrotk/unison.git
cd unison
scripts/setup.sh
```

The script checks for the tools listed under [Requirements](#requirements), and compiles a small test program to make sure they work. On macOS with Homebrew, it offers to install OCaml if it's missing; for anything else that's missing, it prints the command that installs it and stops. It then builds the fork, installs it as `~/.local/bin/unison`, and warns if that folder isn't in your search path or if another Unison comes earlier in it. It doesn't change any of your shell's startup files. To install into a different folder, give it with `--bin-dir`, and run `scripts/setup.sh --help` for the other options.

### Manual installation

After installing the tools listed under [Requirements](#requirements), clone the repository and build the fork:

```sh
git clone https://github.com/mcrotk/unison.git
cd unison
make
```

The build leaves the program at `src/unison` in the clone. Copy it into a folder that comes earlier in your search path than any other Unison, such as `~/.local/bin` in a typical setup:

```sh
rm -f ~/.local/bin/unison
cp src/unison ~/.local/bin/unison
```

On macOS, remove the old copy before installing a new one, as above. Copying a new build over an existing file leaves macOS with a stale code signature for it, and the new build is then killed as soon as it starts.

## Usage

The fork is used exactly like Unison 2.54.0, and `unison -version` reports `2.54.0+mcrotk` so you can tell which build is running. A shell that was already open during the installation may keep running a previously installed Unison until you run `hash -r` in it. It reads and writes the same archives as Unison 2.54.0, so existing synchronizations carry on as before.

To have long paths shortened, give the fork the terminal's width in the `COLUMNS` environment variable. Shells such as zsh and bash keep that variable set to the terminal's width, but they don't pass it to the programs they run, so it has to be passed on explicitly. Writing the assignment in front of the command passes the shell's current value to that one run:

```sh
COLUMNS=$COLUMNS unison ~/Movies ~/Dropbox/Movies
```

To pass it on every run, add an alias like the one below to your shell's startup file, which is `~/.zshrc` for zsh and `~/.bashrc` for bash. The single quotes make the shell read the width each time the alias is used, rather than once when it's defined:

```sh
alias unison='COLUMNS=$COLUMNS unison'
```

Alternatively, export the variable from the startup file, which passes it to every program the shell starts:

```sh
export COLUMNS
```

zsh keeps an exported `COLUMNS` up to date as the window is resized, so each program receives the width at the moment it starts. Some other programs also read `COLUMNS` instead of asking the terminal for its size. That's usually harmless, but it can change how they lay out output that's going somewhere other than the terminal, such as into a file.

Whichever way it's passed, Unison uses the width at the moment it starts, so resizing the window during a run has no effect until the next one. Without `COLUMNS`, rows with long paths wrap as they do in Unison 2.54.0.

## Development

The fork's changes were written with assistance from Claude Code. The Unison project has strict rules against LLM-assisted code (see its [CONTRIBUTING.md](https://github.com/bcpierce00/unison/blob/master/CONTRIBUTING.md)), so the changes aren't offered upstream; if those rules are ever relaxed, the fork's maintainer would be glad to offer them for merging into Unison. Until then, please report problems with this build here rather than to the Unison project.

Unison's own test suite (`unison -selftest`) passes on the fork, with output identical to Unison 2.54.0's apart from the version. Unison's continuous integration, run on the fork, also built it and ran its tests on macOS, Linux and Windows, including self-tests between a Unison client and server, which use the same protocol as remote synchronization. Unison's graphical interfaces, which also use the new labels at their own widths, compiled on all three systems but haven't been tried, and compatibility with older versions of Unison over a network hasn't been checked. Day-to-day use so far has been through the text interface on macOS.

## License

As a modified version of Unison, the fork is released under the same license, the GNU General Public License, version 3 (GPLv3); see [LICENSE](../LICENSE) for the full text. As the license requires, each file the fork changes carries a notice that it was modified.
