require "fileutils"
require "json"
overlay,out=ARGV
raise if File.exist?(out)
FileUtils.mkdir_p("#{out}/sig")
FileUtils.mkdir_p("#{out}/app")
ledger=JSON.parse(File.read(overlay+".json"))
row=ledger["rows"].fetch(0)
text=File.read("#{overlay}/mod/mod_controller.rbs")
protocol=text[text.index("interface "+row["interface"])..]
File.write("#{out}/sig/test.rbs",<<~RBS)
  class ActiveSupport
    class TimeWithZone
    end
  end
  #{protocol}
  class One
    def where: (created_at: ::Range[(::ActiveSupport::TimeWithZone | ::Time)?]) -> ::String
  end
  class Two
    def where: (created_at: ::Range[(::ActiveSupport::TimeWithZone | ::Time)?]) -> ::Integer
  end
  class Wrong
    def where: (id: ::Integer) -> ::Integer
  end
  class Probe
    private def period: #{row["signature"]}
    def run: () -> void
  end
RBS
File.write("#{out}/app/test.rb",<<~RUBY)
  class Probe
    def run
      period(One.new)
      period(Two.new)
      period(Wrong.new)
    end
  end
RUBY
File.write("#{out}/Steepfile","target :probe do\n  signature \"sig\"\n  check \"app\"\nend\n")
Dir.chdir(out) do
  system(ENV.fetch("SCARP_EXECUTABLE"),"check","--format=json","--calls","--results","--output=result.json")
  result=JSON.parse(File.read("result.json"))["files"].find { _1["path"]=="app/test.rb" }
  p result.fetch("calls").select { _1["method_name"]=="period" }.map { _1.values_at("start","return_type","kind") }
  p result["diagnostics"].map { _1.values_at("start","code") }
end
file=JSON.parse(File.read("#{out}/result.json"))["files"].find { _1["path"]=="app/test.rb" }
raise unless file["calls"].select { _1["method_name"]=="period" }.map { _1["return_type"] }==["::String","::Integer","untyped"]
raise unless file["diagnostics"].map { [_1.dig("start","line"),_1["code"]] }==[[5,"Ruby::ArgumentTypeMismatch"]]
