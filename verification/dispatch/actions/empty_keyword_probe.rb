require "sigfactory"
require "json"
require "tmpdir"
exe=File.realpath(ARGV.fetch(0))
Dir.mktmpdir do |dir|
  Dir.mkdir(dir+"/sig")
  File.write(dir+"/Steepfile",<<~CODE)
    target :demo do
      signature "sig"
      check "sample.rb"
    end
  CODE
  File.write(dir+"/sig/sample.rbs",<<~RBS)
    class Demo
      def f: (?label: String, **bot options) -> String
      def run: () -> void
    end
  RBS
  File.write(dir+"/sample.rb",<<~CODE)
    class Demo
      def run
        f
        f(label: "ok")
        f(extra: 1)
        f(extra: nil)
        f(**{})
        f(**{extra: 1})
      end
    end
  CODE
  a=Sigfactory::Project.new(dir).call_files(["sample.rb"])
  Dir.chdir(dir) do
    system(exe,"check","--format=json","--calls","--results","--output=report.json")
    raise unless [0,1].include?($?.exitstatus)
  end
  b=JSON.parse(File.read(dir+"/report.json")).fetch("files")
  [a,b].each do |files|
    calls=JSON.parse(JSON.generate(files)).find{|f|f["path"]=="sample.rb"}.fetch("calls")
    results=calls.select{|r|r["method_name"]=="f"}.map{|r|[r["start"]["line"],r["kind"]]}.sort
    raise results.inspect unless results==[[3,"typed"],[4,"typed"],[5,"error"],[6,"error"],[7,"typed"],[8,"error"]]
    p results
  end
end
