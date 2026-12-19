require "tmpdir"
require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"
require "rubygems/package"

# Index singleton definitions in the archive itself, not the unpacked tree.
def methods_in(n,path=[],singleton=false,&emit)
  case n
  when Prism::ModuleNode,Prism::ClassNode
    return unless n.constant_path.slice.match?(/\A[A-Z]\w*\z/)
    path=path+[n.constant_path.slice]
    singleton=false
  when Prism::SingletonClassNode
    return unless n.expression.slice=="self"
    singleton=true
  when Prism::DefNode
    yield [path.join("::"),n.name],n if n.receiver ? n.receiver.slice=="self" : singleton
    return
  end
  n.compact_child_nodes.each { methods_in(_1,path,singleton,&emit) }
end

def literal_exit(fn)
  return if fn.parameters || !fn.body.is_a?(Prism::StatementsNode) || fn.body.body.size!=1
  expr=fn.body.body.first
  if Prism::CallNode === expr && expr.attribute_write? && !expr.safe_navigation? && !expr.block
    return if expr.breadth_first_search { |n| Prism::ReturnNode === n || Prism::BlockNode === n }
    expr=expr.arguments.arguments.last
  end
  case expr
  when Prism::TrueNode,Prism::FalseNode then expr.slice
  when Prism::IntegerNode then "::Integer"
  when Prism::StringNode then "::String"
  end
end

root,prefix,saved,prior,dest,*gems=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
lock=File.read("#{root}/Gemfile.lock")
methods=Hash.new { |h,k| h[k]=[] }
gems.each do |gem|
  digest=Digest::SHA256.file(gem).hexdigest
  raise unless lock.lines.any? { _1.strip.end_with?(" sha256=#{digest}") }
  Dir.mktmpdir do |dir|
    Gem::Package.new(gem).extract_files(dir,"lib/*")
    Dir.glob("lib/**/*.rb",base:dir).each do |file|
      parsed=Prism.parse_file("#{dir}/#{file}")
      raise file unless parsed.success?
      methods_in(parsed.value) do |key,fn|
        methods[key]<<{digest:,file:,byte:fn.name_loc.start_offset,type:literal_exit(fn)}
      end
    end
  end
end
FileUtils.cp_r(prior,dest)
added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["old"]=="untyped" && r["match"] && r["hosts"].any?
  next unless facts["controllers"].select { _1.dig("defined",r["name"])==r.slice("path","line") }.map { _1["name"] }.sort==r["hosts"].sort
  src=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode === n && n.name_loc.start_offset==r["byte"] }
  next unless Prism::StatementsNode === fn.body && fn.body.body.one?
  guard=fn.body.body.first
  next unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
  next if guard.breadth_first_search { |n| Prism::ReturnNode === n || Prism::BlockNode === n }
  send=guard.statements.body.first
  next unless Prism::CallNode === send && [Prism::ConstantReadNode,Prism::ConstantPathNode].any? { _1===send.receiver } && !send.arguments && !send.block
  key=[send.receiver.slice,send.name]
  next unless methods[key].one? && methods[key].first[:type]
  type="(#{methods[key].first[:type]} | nil)"
  path="#{dest}/#{r["file"]}"
  text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
  pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
  next unless text.scan(pattern).one?
  text.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","path","byte","sha","hosts").merge(key:,type:,guard:guard.predicate.slice,definition:methods[key].first)
end
p added
File.write(dest+".json",JSON.pretty_generate({added:,verified:false,source_lock:Digest::SHA256.hexdigest(lock),
  boot_lock:facts.dig("inputs","files","Gemfile.lock"),boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
  assumptions:["boot loads identical gem, singleton dispatch to indexed definition, ordinary assignment and if"]}))
