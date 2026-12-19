require_relative "forward_catalog"
base,out = ARGV
full = pin("#{base}/full.rbs","7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b")
old = full.lines.grep(/def self\.readthrough_cache:/)
raise unless old.size == 1
decl = old.first
broad = "(::Integer | ::Float | nil)"
raise unless decl == "  def self.readthrough_cache: (::String) { (::Proc) -> #{broad} } -> #{broad}\n"
generic = "  def self.readthrough_cache: [A < #{broad}] (::String) { (::Proc) -> A } -> (::Integer | A)\n"
arms = ["::Integer","nil","::Float",broad].zip(["::Integer","::Integer?","(::Integer | ::Float)",broad])
arms.insert(3,["::Integer?","::Integer?"],["(::Integer | ::Float)","(::Integer | ::Float)"])
multi = "  def self.readthrough_cache: "+arms.map { |a,b| "(::String) { (::Proc) -> #{a} } -> #{b}" }.join("\n    | ")+"\n"
api = "class Probe\n  def self.i: (Integer) -> nil\n  def self.n: (Integer?) -> nil\n  def self.f: (Integer | Float) -> nil\nend\n"
body = ["1","nil","0.5","'bad'","rand(2).zero? ? 1 : nil","rand(2).zero? ? 1 : 0.5"].product(%w[i n f]).map { |v,k| "Probe.#{k}(Keystore.readthrough_cache('x') { |p| #{v} })\n" }.join
body << ["break 'outside'","next 1","next nil","break 1","break nil"].map { |v| "Probe.i(Keystore.readthrough_cache('x') { |p| #{v} })\n" }.join
table = {}
{"old"=>decl,"generic"=>generic,"multi"=>multi}.each do |mode,line|
  sig = "class ::Keystore\n#{line}end\n"
  RBS::Parser.parse_signature(sig)
  path = "#{out}/#{mode}"
  FileUtils.mkdir_p("#{path}/sig")
  File.write("#{path}/sig/test.rbs",sig+api)
  File.write("#{path}/Steepfile","target :sample do\n signature 'sig'\n check 'case.rb'\nend\n")
  File.write("#{path}/case.rb",body)
  log,status = Open3.capture2e("steep","check","-j","1",chdir:path)
  File.write("#{path}/log",log)
  raise log unless status.exitstatus == 1 && !log.match?(/^sig\//)
  a = log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/).map { |n,s| [n.to_i,s] }
  raw,status = Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:path)
  files = JSON.parse(raw).fetch("files")
  f = files.find { |x| x["path"] == "case.rb" }
  raise unless status.exitstatus == 1 && f["status"] == "typed" && f["unchecked"] == [] &&
    (files-[f]).all? { |x| x.fetch("diagnostics",[]).empty? }
  b = f["diagnostics"].map { |x| [x["start"]["line"],x["severity"]] }
  table[mode] = [a,b,f["calls"]]
  raise unless a.sort == b.sort; p [mode,a]
end
File.write("#{out}/consumers.json",JSON.generate(table))
unsafe = [4,6,7,8,10,11,12,13,15,16,17]
raise unless table["old"].first.select { |_,s| s=="error" }.map(&:first) == (1..23).to_a
%w[generic multi].zip(%w[warning error]).each do |mode,severity|
  raise unless table[mode].first.sort == unsafe.map { |n| [n,severity] }
end
log,status = Open3.capture2e("lean","--run","#{__dir__}/CacheThrough.lean")
raise log unless status.success?
puts log
generated = "  def self.readthrough_cache: "+log.lines.grep(/^\(/).map(&:chomp).join("\n    | ")+"\n"
raise unless generated == multi
def read_all(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m.kind,m.name,m.visibility,branches(m)] }
  end
end
File.write("#{out}/full.rbs",full.sub(decl,generated))
before = read_all(full)
after = read_all(File.read("#{out}/full.rbs"))
changes = before.zip(after).reject { |l,r| l==r }
raise unless before.size==after.size && changes.one?
p changes
raise unless changes.first.last == ["::Keystore", :singleton, :readthrough_cache, nil,
  arms.map { |a,b| "(::String) { (::Proc) -> #{a} } -> #{b}" }]
tree = Prism.parse(body)
raise unless tree.success?
controls = tree.value.statements.body.drop(18).map do |stmt|
  raise unless stmt.receiver.slice=="Probe" && stmt.name==:i && stmt.arguments.arguments.one?
  send = stmt.arguments.arguments.first
  raise unless send.receiver.slice=="Keystore" && send.name==:readthrough_cache &&
    send.arguments.slice=="'x'" && send.block.body.body.one?
  exit_node = send.block.body.body.first
  op = {Prism::NextNode=>"next",Prism::BreakNode=>"break"}.fetch(exit_node.class)
  raise unless exit_node.arguments.arguments.one?
  tag = {Prism::IntegerNode=>"int",Prism::StringNode=>"text",Prism::NilNode=>"nil"}.fetch(exit_node.arguments.arguments.first.class)
  "#{op}:#{tag}"
end
File.write("#{out}/CacheThrough.lean",File.read("#{__dir__}/CacheThrough.lean").split(/^def main/).first)
raise unless system("lean","-o","CacheThrough.olean","CacheThrough.lean",chdir:out)
log,status = Open3.capture2e({"LEAN_PATH"=>out},"lean","--run","#{__dir__}/ThroughControl.lean",*controls,"unknown")
puts log
raise unless status.success? && JSON.parse(log.lines.last)==[false,true,false,true,false,nil]
