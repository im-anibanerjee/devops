#!/bin/sh
# copies this folder to a new folder and adds the wheels folder the offline Dockerfile installs from
# usage: tools/make_offline_context.sh /tmp/d07-ctx /path/to/wheels
set -e
dest="$1"; wheels="$2"
rm -rf "$dest"
mkdir -p "$dest"
cp -r "$(dirname "$0")/../." "$dest/"
cp -r "$wheels" "$dest/wheels"
echo "context ready in $dest"
