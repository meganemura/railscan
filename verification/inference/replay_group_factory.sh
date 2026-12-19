#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
FACTORY_FIXTURE=1 exec bash "$dir/replay_group_storage.sh" "$@"
