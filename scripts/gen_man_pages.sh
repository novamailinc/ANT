#!/bin/bash

# Usage: ./gen_man_pages.sh DESTDIR PREFIX

# Check if antcli is installed.
function check_antcli_installed() {
    if [[ ! $(command -v antcli) ]]
    then
        echo "antcli could not be found. Please install antcli before running this script."
        exit 1
    fi
}

DESTDIR="$1"
PREFIX="$2"
FULLPATH="$DESTDIR$PREFIX"

check_antcli_installed

# Ignore warnings regarding HTMLBlock detection in go-md2man package
# since using "<...>" is part of our docs.
antcli generatemanpage 2>&1 | grep -v "go-md2man does not handle node type HTMLSpan" || true

mkdir -p "$FULLPATH/share/man/man1"

echo "Installing man pages to $FULLPATH/share/man/man1."
install -m 644 ant.1 "$FULLPATH/share/man/man1/ant.1"
install -m 644 antcli.1 "$FULLPATH/share/man/man1/antcli.1"

# Remove antcli.1 and ant.1 artifacts from the current working directory.
rm -f antcli.1 ant.1
