require "fileutils"
require "json"
require "digest"
bin,parser,dir=ARGV.map{|a|File.expand_path(a)}
FileUtils.mkdir_p(dir)
Dir.chdir(dir)
FileUtils.mkdir_p(%w[app sig])
File.write("Steepfile",%Q(target :app do\n  check "app"\n  signature "sig"\nend\n))
all=[]
Dir["#{parser}/lib/parser/ruby[0-9][0-9].rb"].sort.each do |path|
  src=File.read(path)
  name=src[/class (Ruby\d+) < Parser::Base/,1] or raise path
  File.write("app/input.rb",src)
  defs=src.scan(/^def (_reduce_\d+)\(val, _values, result\)/).flatten
  raise if defs.empty?
  sig="module Parser\n class Base\n end\n class #{name} < Base\n"
  defs.each{|m|sig<<" def #{m}: (untyped, untyped, untyped) -> untyped\n"}
  File.write("sig/parser.rbs",sig+" end\nend\n")
  report="#{name}.json"
  raise if File.exist?(report)
  system(bin,"check","--format=json","--results","--with-fixes","--output=#{report}",out:"check.log",err:[:child,:out])
  raise unless [0,1].include?($?.exitstatus)
  system(RbConfig.ruby,File.join(__dir__,"shell290.rb"),report,exception:true)
  data=JSON.parse(File.read("shell290.json"))
  raise unless data["rows"].map{|r|r["key"].last}.sort==defs.sort
  all<<data.merge(name:,binary:Digest::SHA256.file(bin).hexdigest,signature:Digest::SHA256.file("sig/parser.rbs").hexdigest)
  File.unlink(report)
end
File.write("all291.json",JSON.generate(all))
p all.flat_map{|d|d["rows"].map{|r|r["status"]}}.tally
