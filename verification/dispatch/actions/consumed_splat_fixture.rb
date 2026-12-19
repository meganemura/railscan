require "fileutils"
out=ARGV.fetch(0)
FileUtils.mkdir_p(out+"/sig")
File.write(out+"/Steepfile",<<~RUBY)
  target :probe do
    signature "sig"
    check "sample.rb"
  end
RUBY
File.write(out+"/sig/sample.rbs",<<~RBS)
  class Probe
    def pair: (String, Integer) -> String
    def optional: (?String, ?Integer) -> String
    def many: (*[String, Integer]) -> String
    def mixed: (Integer, String, Integer, Symbol) -> String
    def choose: (String, Integer) -> String
              | (Integer, String) -> Integer
    def single: ([String, Integer]) -> String
    def run: ([String, Integer], [Integer, String], Array[[String, Integer]], [String, Integer, Integer]) -> void
  end
RBS
File.write(out+"/sample.rb",<<~RUBY)
  class Probe
    def run(ok, wrong, pairs, long)
      pair(*ok)
      optional(*ok)
      pair(*wrong)
      pair(*long)
      many(*pairs)
      many(*ok)
      mixed(1, *ok, :end)
      mixed(1, *wrong, :end)
      choose(*ok)
      choose(*wrong)
      single(*[ok])
      single(*ok)
      pair(*["x", 1])
      pair(*[1, "x"])
      optional(*nil)
      pair(*nil)
      pair("x", *nil, 1)
      pair("x", *nil, :bad)
      optional(*[nil])
      optional(*nil, "x")
    end
  end
RUBY
