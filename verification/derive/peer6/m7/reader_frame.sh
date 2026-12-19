#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/reader_frame.rb" verification/targets/lobsters "$o"
lean --run "$d/ReaderFrame.lean" "$o"
ruby -r"./$d/lb_setter_read.rb" -e '
dir=ARGV.first
expected={%w[::Story latest_comment_id]=>"() -> nil",%w[::Tag stories_count]=>"() -> nil",
          %w[::HatRequest rejection_comment]=>"() -> nil"}
raise unless expected==members("#{dir}/frame_only.rbs")
raise unless (members("#{dir}/roots20.rbs").keys & expected.keys).empty?
expected.each_key do |_,name|
  probe=Class.new {attr_accessor name}.new
  raise unless probe.public_send(name).nil?
  other=probe
  other.public_send("#{name}=",42)
  raise unless probe.public_send(name)==42
end' "$o"
