#!/bin/sh
printf '\033c\033]0;%s\a' R3MIXED
base_path="$(dirname "$(realpath "$0")")"
"$base_path/R3MIXED.x86_64" "$@"
