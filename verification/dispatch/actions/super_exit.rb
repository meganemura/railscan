require_relative "forward_exit"

def registration(fn)
  return unless Prism::StatementsNode===fn.body && fn.body.body.one?
  guard=fn.body.body.first
  return unless Prism::IfNode===guard && !guard.subsequent && guard.statements
  tail=guard.statements.body.last
  return unless Prism::CallNode===tail && !tail.receiver && %i[before_action after_action around_action].include?(tail.name) &&
    Prism::BlockNode===tail.block && tail.arguments&.arguments&.one?
  options=tail.arguments.arguments.first
  return unless Prism::CallNode===options && options.name==:merge && Prism::HashNode===options.receiver
  return unless [Prism::ReturnNode,Prism::BreakNode,Prism::NextNode].all? { all(fn,_1).empty? }
  {guard:guard.predicate.slice,api:tail.name,line:tail.location.start_line,options:options.slice}
end

root,prefix,saved,prior,dest,gem=ARGV
raise if File.exist?(dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
lock=File.read("#{root}/Gemfile.lock")
targets=[]
if gem
  digest=Digest::SHA256.file(gem).hexdigest
  raise unless lock.lines.any? { _1.strip.end_with?(" sha256=#{digest}") }
  Dir.mktmpdir do |dir|
    Gem::Package.new(gem).extract_files(dir,"lib/*")
    Dir.glob("lib/**/*.rb",base:dir).each do |file|
      tree=Prism.parse_file("#{dir}/#{file}")
      raise file unless tree.success?
      modules=all(tree.value,Prism::ModuleNode)
      modules.each do |mod|
        next unless mod.constant_path.slice=="ClassMethods" && Prism::StatementsNode===mod.body
        mod.body.body.grep(Prism::DefNode).each do |fn|
          proof=registration(fn) or next
          owner=modules.select { _1.location.start_offset<fn.location.start_offset && _1.location.end_offset>=fn.location.end_offset }.map { _1.constant_path.slice }.join("::")
          targets<<{digest:,file:,owner:,name:fn.name,byte:fn.name_loc.start_offset,proof:}
        end
      end
    end
  end
end
FileUtils.cp_r(prior,dest)
added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless r["old"]=="untyped"
  hits=targets.select { _1[:name].to_s==r["name"] }
  next unless hits.one?
  src=File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==r["byte"] }
  next unless fn.receiver&.slice=="self" && Prism::StatementsNode===fn.body && fn.body.body.one? &&
    Prism::SuperNode===fn.body.body.first && all(fn,Prism::ReturnNode).empty?
  path="#{dest}/#{r["file"]}"
  text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
  pattern=/^(  def self\.#{Regexp.escape(r["name"])}: .* -> )untyped$/
  next unless text.scan(pattern).one?
  type="::Array[::Proc]?"
  text.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","path","byte","sha").merge(type:,target:hits.first,super_call:fn.body.slice,
    binding_verified:false,assumptions:["all receiving singleton chains reach this ClassMethods super implementation",
      "block only registration with one plain options hash; stable Rails callback macro and _insert_callbacks returning callbacks.each",
      "standard Array, Hash and options methods; guard false yields nil; no block execution during registration"])
end
p added.map { [_1["name"],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({added:,verified:false,source_lock:Digest::SHA256.hexdigest(lock),
  boot_lock:facts.dig("inputs","files","Gemfile.lock"),boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest}))
