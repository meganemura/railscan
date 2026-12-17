require "prism"
require "digest"
require "fileutils"
require "json"
require "rbs"
# Snapshot replay for an isolated study. ROOT has the latest upstream signatures.
# Each invocation starts anew. Never mutate the input or count API adapters as slots.
root,out,mode=ARGV
raise "new OUT required" if File.exist?(out)
raise "specify conditional or off" unless %w[conditional off].include?(mode)
manifest=JSON.parse(File.read("#{__dir__}/generated.json"))
facts=JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
src=facts["inputs"]["files"].select { |k,v| k.start_with?("app/controllers/","app/models/","app/helpers/") }.sort
hash=->(v){Digest::SHA256.hexdigest(JSON.generate(v))}
raise "source or Rails mismatch" unless hash.call(src)==manifest["sources"] && facts["rails"]==manifest["rails"]
src.each { |path,sha| raise path unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha }
callbacks=facts["controllers"].sort_by { _1["name"] }.map { _1.values_at("name","callbacks") }
blocked=ENV.fetch("REVOKE","").split(",")
blocked<<"callback" unless hash.call(callbacks)==manifest["callbacks"]
raise unless (blocked-%w[callback cache permission]).empty?
FileUtils.mkdir_p(out)
FileUtils.cp_r("#{root}/sig",out)
folder="#{out}/sig/sigfactory"
controllers=facts["controllers"].to_h { [_1["name"],_1] }
proposals=manifest["results"].to_h { |r| [r.first(4),r] }
def method_in(text,owner,name,kind)
  matches=RBS::Parser.parse_signature(text).last.flat_map do |c|
    next [] unless c.respond_to?(:members) && c.name.to_s==owner
    c.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==kind && _1.name.to_s==name }
  end
  matches.first if matches.one? && matches.first.overloads.one?
end
def permission(files,folder,items)
  file="action_controller/parameters.rbs"
  text=File.read("#{folder}/#{file}")
  unless text.include?("interface ::_AllowedParameters")
    return false unless text.sub!(/^(  def permitted\?: .* -> )untyped$/,'\1bool') || text.match?(/^  def permitted\?: .* -> bool$/)
    text << "\ninterface ::_AllowedParameters\n  def permitted?: () -> true\nend\n"
    files[file]=text
  end
  items.each do |owner,method,file|
    text=files.fetch(file) { File.read("#{folder}/#{file}") }
    cls=nil
    member=nil
    options=[]
    lines=text.lines
    lines.each_with_index do |line,i|
      cls=line.split[1] if line.start_with?("class ","module ","interface ")
      member=$1 if line =~ /^  def (\S+): /
      next unless cls==owner && member==method
      options<<i if line.include?("| (::Hash[::String, untyped] attributes)")
    end
    return false unless options.one?
    pos=options.first
    extra=lines[pos].sub("::Hash[::String, untyped]","(::ActionController::Parameters & ::_AllowedParameters)")
    lines.insert(pos+1,extra) unless lines.include?(extra)
    files[file]=lines.join
  end
  true
end
rows=[]
Dir.glob("app/controllers/**/*.rb",base:root).sort.each do |path|
  tree=Prism.parse(File.binread("#{root}/#{path}"))
  raise path unless tree.success?
  walk=lambda do |node,owner|
    case node
    when Prism::ClassNode,Prism::ModuleNode
      raw=node.constant_path.slice
      owner=raw.start_with?("::") ? raw : "#{owner}::#{raw}"
    when Prism::DefNode
      name=node.name.to_s
      byte=node.name_loc.start_offset
      kind=node.receiver ? :singleton : :instance
      args=node.parameters&.compact_child_nodes&.map { [_1.type,_1.location.start_offset,_1.respond_to?(:name) ? _1.name : nil] } || []
      proposal=proposals[[path,byte,owner,name]]
      rows<<{path:,sha:facts.dig("inputs","files",path),owner:,kind:,name:,byte:,line:node.location.start_line,
        def_byte:node.location.start_offset,arguments:args,proposal:,status:proposal ? "pending" : "no_proposal"}
    end
    node.compact_child_nodes.each { walk.call(_1,owner) }
  end
  walk.call(tree.value,nil)
end
raise "denominator mismatch" unless rows.size==262 && rows.count { _1[:proposal] }==proposals.size
# The producer is considered first. A conflict cannot justify a dependent wrapper.
rows.select { _1[:proposal] }.sort_by { _1[:proposal][6].include?("cache") ? 1 : 0 }.each do |r|
  path,byte,owner,name,file,line,deps,items=r.delete(:proposal)
  r[:dependencies]=deps
  r[:file]=file
  r[:status]=catch(:skip) do
    throw :skip,"disabled" unless mode=="conditional" && (deps & blocked).empty?
    throw :skip,"binding" unless r[:kind]==:instance && controllers.dig(owner,"defined",name)=={"path"=>path,"line"=>r[:line]}
    target="#{folder}/#{file}"
    throw :skip,"missing" unless File.file?(target)
    text=File.read(target)
    actual=method_in(text,owner,name,:instance)
    candidate=method_in("class #{owner}\n  #{line}\nend\n",owner,name,:instance)
    throw :skip,"shape" unless actual && candidate
    cur,want=[actual,candidate].map { _1.overloads.first.method_type.type.return_type }
    r[:current]=cur.to_s
    r[:proposed]=want.to_s
    throw :skip,"duplicate" if cur.to_s==want.to_s
    if deps.include?("cache")
      producer=rows.find { _1[:owner]==owner && _1[:name]=="paginate" }
      throw :skip,"producer" unless producer && %w[added duplicate refined].include?(producer[:status])
    end
    refinement=cur.to_s=="::Array[untyped]" && want.is_a?(RBS::Types::Tuple)
    throw :skip,"conflict" unless cur.to_s=="untyped" || refinement
    edits={}
    throw :skip,"permission_shape" if items && !permission(edits,folder,items)
    if deps.include?("cache")
      old=actual.overloads.first.method_type.block
      throw :skip,"block_conflict" unless old && old.location.source=="?{ (?) -> untyped }"
    end
    loc=cur.location
    text[loc.start_pos...loc.end_pos]=line.split(" -> ").last
    if deps.include?("cache")
      loc=old.location
      text[loc.start_pos...loc.end_pos]=candidate.overloads.first.method_type.block.location.source
    end
    if want.to_s.include?("::_ModNotificationUnread")
      throw :skip,"scope" unless facts["models"].any? { _1["name"]=="ModNotification" && _1["scopes"].include?("unread") }
      throw :skip,"interface_conflict" if text.include?("interface _ModNotificationUnread")
      text << "\ninterface _ModNotificationUnread\n  def unread: () -> ::ActiveRecord::Relation\nend\n"
    end
    edits[file]=text
    edits.each_value { RBS::Parser.parse_signature(_1) }
    edits.each { |f,t| File.write("#{folder}/#{f}",t) }
    refinement ? "refined" : "added"
  end
end
p totals=rows.map { _1[:status] }.tally
File.write("#{out}/dispatch.json",JSON.pretty_generate({rows:,totals:,blocked:,mode:,verified:false,
  facts:Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest,revision:manifest["revision"]}))
