require "tmpdir"
require "prism"
require "json"
require "digest"
require "fileutils"
require "rbs"
require "rubygems/package"

def all(n,klass)
  out=[]
  n.breadth_first_search { |v| out<<v if klass===v; false }
  out
end

def delegation(fn)
  return unless fn.parameters&.rest && fn.parameters.compact_child_nodes.one? && Prism::StatementsNode===fn.body
  guard,tail=fn.body.body
  return unless fn.body.body.size==2 && Prism::UnlessNode===guard && !guard.else_clause &&
    guard.statements.slice=="return" && Prism::CallNode===tail && tail.receiver && !tail.block &&
    tail.arguments&.slice=="*#{fn.parameters.rest.name}"
  [tail.receiver.slice,tail.name,guard.predicate.slice]
end

def identity(fn)
  return unless fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes.one? && Prism::StatementsNode===fn.body
  name=fn.parameters.requireds.first.name
  *before,last=fn.body.body
  return unless Prism::InstanceVariableWriteNode===last && last.value.slice==name.to_s
  return unless before.all? { |c| Prism::CallNode===c && !c.receiver && !c.block && c.arguments&.slice=="#{name}, Hash" }
  last.name
end

def archive_edges(gem,lock)
  digest=Digest::SHA256.file(gem).hexdigest
  raise unless lock.lines.any? { _1.strip.end_with?(" sha256=#{digest}") }
  delegates=[]
  sinks=[]
  Dir.mktmpdir do |dir|
    Gem::Package.new(gem).extract_files(dir,"lib/*")
    Dir.glob("lib/**/*.rb",base:dir).each do |file|
      tree=Prism.parse_file("#{dir}/#{file}")
      raise file unless tree.success?
      all(tree.value,Prism::ModuleNode).each do |mod|
        next unless Prism::StatementsNode===mod.body
        mod.body.body.each do |owner|
          next unless Prism::ClassNode===owner || Prism::SingletonClassNode===owner && owner.expression.slice=="self"
          next unless Prism::StatementsNode===owner.body
          owner.body.body.grep(Prism::DefNode).each do |fn|
            next if fn.receiver
            site={digest:,file:,byte:fn.name_loc.start_offset,namespace:mod.constant_path.slice,name:fn.name}
            if Prism::ClassNode===owner && (slot=identity(fn))
              sinks<<site.merge(slot:,klass:owner.constant_path.slice)
            elsif Prism::SingletonClassNode===owner && (edge=delegation(fn))
              delegates<<site.merge(edge:)
            end
          end
        end
      end
    end
  end
  delegates.filter_map do |site|
    receiver,name,_=site[:edge]
    candidates=sinks.select { _1[:namespace]==site[:namespace] && _1[:name]==name }
    next unless candidates.one?
    [site,candidates.first,{assume:"#{receiver} dispatches to #{candidates.first[:klass]}##{name}"}]
  end
end

def keywords(call)
  return unless Prism::CallNode===call && !call.block && call.arguments&.arguments&.one?
  hash=call.arguments.arguments.first
  return unless Prism::KeywordHashNode===hash && hash.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key }
  pairs=hash.elements.map { [_1.key.unescaped,_1.value] }
  pairs.to_h if pairs.to_h.size==pairs.size
end

def forward(fn,edges)
  return unless fn.receiver&.slice=="self" && Prism::StatementsNode===fn.body && fn.body.body.one?
  call=fn.body.body.first
  pairs=keywords(call) or return
  return unless fn.parameters && fn.parameters.compact_child_nodes.all? { Prism::RequiredKeywordParameterNode===_1 } &&
    fn.parameters.keywords.map { _1.name.to_s }.sort==pairs.keys.sort
  return unless pairs.all? { |key,val| (Prism::ImplicitNode===val ? val.value : val).then { Prism::LocalVariableReadNode===_1 && _1.name.to_s==key } }
  paths=edges.select { |site,*| site[:namespace]==call.receiver&.slice && site[:name]==call.name }
  [pairs.keys,paths.first] if paths.one?
end

def derive(fn,wrappers,models)
  return unless Prism::StatementsNode===fn.body && all(fn,Prism::ReturnNode).empty?
  last=fn.body.body.last
  if Prism::IfNode===last && !last.subsequent
    guard=last.predicate.slice
    assign,last=last.statements.body
    return unless Prism::InstanceVariableWriteNode===assign
    query=assign.value
    return unless Prism::CallNode===query && query.name==:first && !query.arguments && !query.block &&
      Prism::CallNode===query.receiver && query.receiver.name==:where && !query.receiver.block
    model=models.find { _1["name"]==query.receiver.receiver&.slice } or return
    return unless fn.body.body.last.statements.body.size==2
  end
  pairs=keywords(last) or return
  matches=wrappers.select { |w| w[:owner]==last.receiver&.slice && w[:name]==last.name && w[:keys].sort==pairs.keys.sort }
  return unless matches.one?
  fields=pairs.map do |key,v|
    value=if Prism::NilNode===v
      "nil"
    elsif v.slice=="request.remote_ip"
      "::String"
    elsif assign && Prism::CallNode===v && v.safe_navigation? && v.receiver.slice==assign.name.to_s && !v.arguments && !v.block
      attr=model["attributes"].find { _1["name"]==v.name.to_s && _1["reads"]=="::String" } or return
      "#{attr['reads']}?"
    else
      return
    end
    "#{key}: #{value}"
  end
  ["({ #{fields.join(', ')} } | nil)",{guard:,model:model&.fetch("name"),wrapper:matches.first}]
end

if $PROGRAM_NAME==__FILE__
  root,prefix,saved,prior,dest,gem=ARGV
  raise if File.exist?(dest)
  facts=JSON.parse(File.read("#{saved}/full/facts.json"))
  lock=File.read("#{root}/Gemfile.lock")
  edges=gem ? archive_edges(gem,lock) : []
  wrappers=[]
  facts["inputs"]["files"].each do |path,sha|
    next unless path.start_with?("config/initializers/") && path.end_with?(".rb")
    source=File.binread("#{root}/#{path}")
    raise path unless Digest::SHA256.hexdigest(source)==sha
    all(Prism.parse(source).value,Prism::ModuleNode).each do |mod|
      next unless Prism::StatementsNode===mod.body
      mod.body.body.grep(Prism::DefNode).each do |fn|
        keys,edge=forward(fn,edges)
        wrappers<<{owner:mod.constant_path.slice,name:fn.name,path:,sha:,byte:fn.name_loc.start_offset,keys:,edge:} if edge
      end
    end
  end
  FileUtils.cp_r(prior,dest)
  added=JSON.parse(File.read(prefix+".json")).filter_map do |r|
    next unless r["old"]=="untyped" && r["match"] && r["hosts"].any?
    next unless facts["controllers"].select { _1.dig("defined",r["name"])==r.slice("path","line") }.map { _1["name"] }.sort==r["hosts"].sort
    src=File.binread("#{root}/#{r["path"]}")
    raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
    fn=Prism.parse(src).value.breadth_first_search { |n| Prism::DefNode===n && n.name_loc.start_offset==r["byte"] }
    type,dep=derive(fn,wrappers,facts["models"])
    next unless type
    path="#{dest}/#{r["file"]}"
    text=File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{r["file"]}")
    pattern=/^(  (?:private )?def #{Regexp.escape(r["name"])}: \(\) .* -> )untyped$/
    next unless text.scan(pattern).one?
    text.sub!(pattern) { "#{$1}#{type}" }
    RBS::Parser.parse_signature(text)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path,text)
    r.slice("owner","name","path","byte","sha","hosts").merge(type:,dep:)
  end
  p added.map { [_1["name"],_1[:type]] }
  File.write(dest+".json",JSON.pretty_generate({added:,verified:false,source_lock:Digest::SHA256.hexdigest(lock),
    boot_lock:facts.dig("inputs","files","Gemfile.lock"),boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,
    assumptions:["same archive loaded, stable exact dispatch including scope accessor, no mutation by check or concurrent writers",
      "Rails remote_ip returns String, normal where.first, recorded model reads, keywords forwarded as a symbol hash"]}))
end
