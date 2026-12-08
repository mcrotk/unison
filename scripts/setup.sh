#!/usr/bin/env bash
# Copyright 2026 Michael C. Rotkowitz. Part of the mcrotk fork of Unison, released under the GNU
# General Public License, version 3, like Unison itself; see LICENSE for the full text.
#
# Builds this fork of Unison and installs it, after checking for the tools the build needs.
#
# It checks for a C compiler and make, compiles and links a test program to make sure they
# actually work, and checks for OCaml 4.08 or later. On macOS with Homebrew it offers to install
# OCaml if it's missing; anything else that's missing is reported with the command that installs
# it, since that needs a dialog (Apple's tools) or sudo (Linux packages). It then builds the fork,
# installs the program, and checks that the shell will find it. It never changes shell startup
# files. Written for bash 3.2, the version macOS ships.

set -euo pipefail

# The oldest OCaml that Unison builds with (see INSTALL.md).
MIN_OCAML_MAJOR=4
MIN_OCAML_MINOR=8

# The steps the script reports, for the "[n/STEPS]" in each header.
STEPS=4

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BIN_DIR="$HOME/.local/bin"
ASSUME_YES=false
TEST_COMPILER=true

# --- Output -------------------------------------------------------------------------------------

# Sets the escape codes for styling: only when both outputs go to a terminal and NO_COLOR isn't
# set (the same rules Unison follows), so logs and pipes get plain text.
setup_styles() {
    if [[ -t 1 && -t 2 && -z "${NO_COLOR:-}" && "${TERM:-}" != dumb ]]; then
        BOLD=$'\e[1m'; RED=$'\e[31m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; BLUE=$'\e[34m'
        RESET=$'\e[0m'
    else
        BOLD=""; RED=""; GREEN=""; YELLOW=""; BLUE=""; RESET=""
    fi
}

# Prints the header for step $1 of STEPS, titled $2.
header() { printf '\n%s%s[%s/%s] %s%s\n' "$BOLD" "$BLUE" "$1" "$STEPS" "$2" "$RESET"; }

# Prints a line saying something passed.
ok() { printf '  %s✓%s %s\n' "$GREEN" "$RESET" "$*"; }

# Prints a plain progress line under a header.
note() { printf '    %s\n' "$*"; }

# Prints a warning to stderr.
warn() { printf '  %s! Warning:%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }

# Prints an error to stderr, for when more explanation follows before stopping.
error() { printf '\n%s%s✗ Error:%s %s\n' "$BOLD" "$RED" "$RESET" "$*" >&2; }

# Prints an error to stderr and stops.
die() { error "$@"; exit 1; }

# Prints an indented line of advice to stderr, for after an error message.
hint() { printf '    %s\n' "$*" >&2; }

# Prints the help text.
usage() {
    cat <<EOF
Usage: scripts/setup.sh [--bin-dir DIR] [--yes] [--skip-compiler-test]

Builds this fork of Unison and installs it as DIR/unison (default: ~/.local/bin/unison).
  --bin-dir DIR         install into DIR instead of ~/.local/bin
  --yes                 install missing OCaml with Homebrew without asking (macOS only)
  --skip-compiler-test  don't compile a test program before building
  -h, --help            show this help
EOF
}

# Asks a yes-or-no question and succeeds on yes. With --yes it doesn't ask; without a terminal
# to ask on, it takes no for an answer, so the script never installs anything unattended.
confirm() {
    if $ASSUME_YES; then return 0; fi
    if [[ ! -t 0 ]]; then return 1; fi
    local answer
    read -r -p "  $1 [y/N] " answer
    [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]]
}

# Reads the command-line options into BIN_DIR, ASSUME_YES and TEST_COMPILER.
parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --bin-dir) [[ $# -ge 2 ]] || die "--bin-dir needs a folder"; BIN_DIR=$2; shift 2 ;;
            --yes) ASSUME_YES=true; shift ;;
            --skip-compiler-test) TEST_COMPILER=false; shift ;;
            -h|--help) usage; exit 0 ;;
            *) usage >&2; die "unknown option: $1" ;;
        esac
    done
}

# --- Step 1: build tools ------------------------------------------------------------------------

# Prints the Linux distribution's ID and the IDs it's based on (e.g. "ubuntu debian"), if known.
linux_distro_ids() {
    if [[ -r /etc/os-release ]]; then
        (. /etc/os-release && echo "${ID:-} ${ID_LIKE:-}")
    fi
}

# Prints the command that installs PACKAGE_KIND ("build" or "ocaml") on this Linux distribution,
# or a general hint when the distribution isn't recognized.
linux_install_hint() {
    local kind=$1 ids
    ids=" $(linux_distro_ids) "
    case "$ids" in
        *" debian "*|*" ubuntu "*)
            [[ $kind == build ]] && echo "sudo apt install build-essential" || echo "sudo apt install ocaml" ;;
        *" fedora "*|*" rhel "*)
            [[ $kind == build ]] && echo "sudo dnf install gcc make" || echo "sudo dnf install ocaml" ;;
        *" arch "*)
            [[ $kind == build ]] && echo "sudo pacman -S base-devel" || echo "sudo pacman -S ocaml" ;;
        *)
            [[ $kind == build ]] && echo "your package manager (a C compiler and make)" \
                || echo "your package manager, or opam (https://opam.ocaml.org)" ;;
    esac
}

# Checks that Apple's Command Line Tools (C compiler and make) are installed. Their installer is
# a dialog, so the script can only start it and ask to be run again afterwards.
check_apple_tools() {
    if ! xcode-select -p >/dev/null 2>&1; then
        note "Apple's Command Line Tools (C compiler and make) aren't installed."
        if confirm "Open Apple's installer for them now?"; then
            xcode-select --install || true
            die "finish the installer, then run scripts/setup.sh again"
        fi
        die "Apple's Command Line Tools are needed; install them with: xcode-select --install"
    fi
    ok "Apple's Command Line Tools are installed"
}

# Checks that make and a C compiler are on the PATH (Linux and other systems).
check_unix_tools() {
    local missing=""
    command -v make >/dev/null 2>&1 || missing="make"
    command -v cc >/dev/null 2>&1 || command -v gcc >/dev/null 2>&1 \
        || command -v clang >/dev/null 2>&1 || missing="${missing:+$missing and }a C compiler"
    [[ -z "$missing" ]] || die "$missing not found; install with: $(linux_install_hint build)"
    ok "A C compiler and make are installed"
}

# Prints advice for a C compiler that's installed but can't build programs. On macOS the usual
# cause is an SDK the linker can't read, which the commands below show.
print_compiler_advice() {
    if [[ $(uname -s) == Darwin ]]; then
        hint "On macOS this usually means Apple's Command Line Tools are damaged or mismatched,"
        hint "for example an SDK that's newer than their linker. To check, compare:"
        hint "  xcrun --show-sdk-path     (the SDK the compiler uses)"
        hint "  ls /Library/Developer/CommandLineTools/SDKs/"
        hint "  ld -v                     (the linker's version)"
        hint "Building with an older SDK from that list may work around it:"
        hint "  SDKROOT=/Library/Developer/CommandLineTools/SDKs/<older SDK> scripts/setup.sh"
        hint "Or reinstall the tools:"
        hint "  sudo rm -rf /Library/Developer/CommandLineTools && xcode-select --install"
    else
        hint "Check that your compiler works, or reinstall it: $(linux_install_hint build)"
    fi
    hint "If you're sure the tools are fine, rerun with --skip-compiler-test."
}

# Compiles and links a do-nothing C program, so that a broken compiler or linker shows up here,
# with a clear message, rather than at the end of a long build with an obscure one.
test_compiler() {
    local tmp=${TMPDIR:-/tmp} dir output
    dir=$(mktemp -d "${tmp%/}/unison-setup-cc.XXXXXX")
    printf 'int main(void) { return 0; }\n' >"$dir/test.c"
    if ! output=$(cc "$dir/test.c" -o "$dir/test" 2>&1); then
        rm -rf "$dir"
        error "the C compiler is installed but can't build a test program. It reported:"
        printf '%s\n' "$output" | sed 's/^/    /' >&2
        print_compiler_advice
        exit 1
    fi
    rm -rf "$dir"
    ok "The C compiler can build programs"
}

# Step 1: checks for a C compiler and make, and (unless skipped) that they work.
check_build_tools() {
    header 1 "Build tools"
    if [[ $(uname -s) == Darwin ]]; then check_apple_tools; else check_unix_tools; fi
    if $TEST_COMPILER; then test_compiler; else note "Skipped the compiler test."; fi
}

# --- Step 2: OCaml ------------------------------------------------------------------------------

# Succeeds if the OCaml version given (e.g. "5.4.1") is at least the minimum Unison needs.
# The parts are read as base 10 ("10#"), since bash would otherwise take "08" as bad octal.
ocaml_version_ok() {
    local major minor rest
    IFS=. read -r major minor rest <<<"$1"
    major=$((10#$major)); minor=$((10#${minor:-0}))
    (( major > MIN_OCAML_MAJOR )) || (( major == MIN_OCAML_MAJOR && minor >= MIN_OCAML_MINOR ))
}

# Offers to install OCaml with Homebrew on macOS; elsewhere, says how to install it and stops.
install_ocaml() {
    if [[ $(uname -s) == Darwin ]] && command -v brew >/dev/null 2>&1; then
        if confirm "OCaml isn't installed. Install it with Homebrew (brew install ocaml)?"; then
            brew install ocaml
            return 0
        fi
        die "OCaml is needed; install it with: brew install ocaml"
    fi
    if [[ $(uname -s) == Darwin ]]; then
        die "OCaml is needed; install it with Homebrew (https://brew.sh), then: brew install ocaml"
    fi
    die "OCaml is needed; install it with: $(linux_install_hint ocaml)"
}

# Step 2: checks for OCaml (the build runs both the compiler and the ocaml command), installing
# it if possible, and checks its version.
check_ocaml() {
    header 2 "OCaml"
    if ! command -v ocamlc >/dev/null 2>&1 || ! command -v ocaml >/dev/null 2>&1; then
        install_ocaml
    fi
    local version
    version=$(ocamlc -version)
    ocaml_version_ok "$version" \
        || die "OCaml $version is too old; Unison needs $MIN_OCAML_MAJOR.0$MIN_OCAML_MINOR or later"
    ok "OCaml $version is installed"
}

# --- Steps 3 and 4: building and installing -----------------------------------------------------

# Step 3: builds the fork, keeping make's output in a temporary log (outside the clone, so it
# can't end up in git) and showing the end of it if the build fails.
build() {
    header 3 "Building"
    local log
    local tmp=${TMPDIR:-/tmp}
    log=$(mktemp "${tmp%/}/unison-setup-build.XXXXXX")
    note "Running make (output in $log)..."
    if ! (cd "$ROOT" && make) >"$log" 2>&1; then
        tail -n 20 "$log" | sed 's/^/    /' >&2
        die "the build failed; the full output is in $log"
    fi
    [[ -x "$ROOT/src/unison" ]] || die "the build didn't produce src/unison; see $log"
    rm -f "$log"
    ok "Built src/unison"
}

# Installs the program into BIN_DIR. The old copy is removed first: on macOS, copying over an
# existing program leaves a stale code signature for it, and the new program is killed at once.
install_binary() {
    mkdir -p "$BIN_DIR"
    rm -f "$BIN_DIR/unison"
    cp "$ROOT/src/unison" "$BIN_DIR/unison"
    local version
    version=$("$BIN_DIR/unison" -version) || die "the installed program doesn't run"
    ok "Installed $BIN_DIR/unison ($version)"
}

# Checks that the shell will find the installed program, warning if BIN_DIR isn't in PATH or if
# another unison comes earlier in it.
check_path() {
    case ":$PATH:" in
        *":$BIN_DIR:"*) ;;
        *) warn "$BIN_DIR isn't in your PATH; add it in your shell's startup file."; return 0 ;;
    esac
    local found
    found=$(command -v unison || true)
    if [[ "$found" != "$BIN_DIR/unison" ]]; then
        warn "$found comes before $BIN_DIR/unison in your PATH, so it runs instead;" \
             "move $BIN_DIR earlier in PATH."
    else
        ok "$BIN_DIR is in your PATH, ahead of any other unison"
    fi
}

# Step 4: installs the program and checks that the shell will find it.
install_and_check() {
    header 4 "Installing"
    install_binary
    check_path
}

# Prints how to have long paths shortened, which needs the terminal's width (see the README).
print_next_steps() {
    printf '\n%s%sDone.%s ' "$BOLD" "$GREEN" "$RESET"
    cat <<'EOF'
To have long paths shortened to the terminal's width, pass COLUMNS to Unison, for
example with this alias in your shell's startup file (other ways are in the README, under Usage):

    alias unison='COLUMNS=$COLUMNS unison'

Shells that are already open may still run a previous unison until you run "hash -r".
EOF
}

# Runs the checks, the build and the installation in order.
main() {
    setup_styles
    parse_args "$@"
    [[ -f "$ROOT/src/Makefile.ProjectInfo" ]] || die "run this from a clone of the fork"
    printf '%sSetting up Unison (mcrotk fork) from %s%s\n' "$BOLD" "$ROOT" "$RESET"
    check_build_tools
    check_ocaml
    build
    install_and_check
    print_next_steps
}

main "$@"
