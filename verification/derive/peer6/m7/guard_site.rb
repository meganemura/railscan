require_relative "mint_replay"
require "open3"
execdir,app,prior,out=ARGV
pin("#{execdir}/witness.rb","a6a27d6da7d835b3b5e2cc1ad8befc2bd2fe9681b96e5696e359118907432a34")
pin("#{execdir}/lower.rb","ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1")
require File.expand_path("witness",execdir)
class GuardWitness < Witness
  def term(node)
    case node
    in [:paren,[inner]]
      value,offset=term(inner)
      [{group:{term:value}},offset]
    else super
    end
  end
end
sha="49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755"
src=pin("#{app}/app/controllers/concerns/authentication.rb",sha)
rows=JSON.parse(pin("#{prior}/decoded.json","eb2b22204e6fab0253be4c6597cb7cde8f2403a9d7bc748123a50a052ff50e94"))
raise unless [110,728].all?{|i|rows.fetch(i-2)["type"]=="bool"}
decl=RBS::Parser.parse_signature(File.read("#{prior}/sig/authentication.rbs")).last.first
m=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|x|x.name==:admin_access?}
raise unless m.one? && m.first.overloads.map{|x|x.method_type.type.return_type.to_s}==["bool"]
def read_pair(src,sha)
  parsed=Prism.parse(src)
  raise unless parsed.success?
  hits=[]
  Inventory.walk(parsed.value) do |d,o,s|
    next unless d.name==:admin_access?
    raise unless o=="Authentication" && !s && !d.parameters
    hits<<[GuardWitness.new(d.slice,sha,d.location.start_offset).body("admin_access?"),Lower.new(sha).expr(d.body)]
  end
  raise unless hits.one?
  hits.first
end
pair=read_pair(src,sha)
swapped=read_pair(src.sub("oauth_token? && find_access_token_by_header.admin?","oauth_token? || find_access_token_by_header.admin?"),sha)
other=read_pair(src.sub("find_access_token_by_header.admin?","find_access_token_by_header.other?"),sha)
raise if swapped==pair || other==pair
Dir.mkdir(out)
path="#{out}/pairs.json"
File.write(path,JSON.generate([pair,swapped,other,[pair.first,other.last],[swapped.first,pair.last]]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"CheckGuard.lean"),path)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false,false,false]
