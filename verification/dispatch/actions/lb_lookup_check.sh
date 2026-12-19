# Separate a frozen declaration baseline, an API hypothesis, and a projection.
set -eu
root=$PWD
out=$PWD/${1:?new directory under tmp}
mkdir "$out"
base=tmp/lb-basear-checked/check.VAtvqp
cp -r "$base/sig" "$out/"
mkdir -p "$out/app/models"
cp verification/targets/lobsters/app/models/story.rb "$out/app/models/"
sed 's@app/controllers@app/models@' "$base/Steepfile" > "$out/Steepfile"
export SCARP_RBS_DIR=$(bundle show rbs)
run_checker() {
  (cd "$out" && "$root/tmp/sc1755/target/debug/scarp" check --format=json --calls --results --output="$out/$1.json") || test $? = 1
  test -s "$out/$1.json"
}
run_checker baseline
api=$out/sig/sigfactory/nokogiri.rbs
ruby -rrbs - "$api" <<'RUBY'
path=ARGV.first
s=File.read(path)
raise unless s.sub!(/  def self.`HTML`: .*$/, '  def self.`HTML`: (::String) -> ::Nokogiri::HTML4::Document')
s+=<<~RBS
  module ::Nokogiri::HTML4
    class Document
      def at_css: (::String) -> ::Nokogiri::XML::Node?
    end
  end
  module ::Nokogiri::XML
    class Node
      def attributes: () -> ::Hash[::String, ::Nokogiri::XML::Attr]
    end
    class Attr < Node
      def text: () -> ::String
    end
  end
RBS
RBS::Parser.parse_signature(s)
File.write(path,s)
RUBY
run_checker api
cp tmp/sel2228-none.rbs "$out/sig/sigfactory/story.rbs"
run_checker projection
