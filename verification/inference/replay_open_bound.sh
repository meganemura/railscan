#!/usr/bin/env bash
set -eu
dir=$(dirname "$(realpath "$0")")
export FACTORY_FIXTURE=1 BOUND_FIXTURE=1 POLY_FIXTURE=1 SCC_FIXTURE=1 CHAIN_FIXTURE=1 MODEL_FIXTURE=1 READ_FIXTURE=1 JOIN_FIXTURE=1
sed -e 's|^dir=.*|dir="$3"|' -e '/^class Annotation$/a\  def fill(record)\n    record.note ||= "new"\n    record\n  end\n  def fill_optional(record)\n    return nil if record.nil?\n    return record if @skip\n    record.note ||= "new"\n    record\n  end' "$dir/replay_group_storage.sh" | bash -s -- "$1" "$2" "$dir"
