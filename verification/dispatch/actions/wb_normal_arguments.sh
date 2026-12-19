set -eu
r=$PWD/tmp
d=$PWD/verification/dispatch/actions
ruby "$d/wb_normal_arguments.rb" tmp/wb194/full/facts.json tmp/check1764 tmp/chain2223/4.ivar tmp/normal
cd ../dispatch-product
bundle exec ruby "$d/wb_private_delta.rb" "$r/private2200.json" "$r/check1764" "$r/normal" "$r/normal.json" |sed -n "1p"
