require "json"
require "digest"
require "prism"
require "rbs"
require "fileutils"

# Small grammar for a lookup whose array result must pass a later send.
def match_gate(n,models,external)
  return unless Prism::StatementsNode === n.body && n.body.body.size == 4
  first,second,third,last = n.body.body
  return unless Prism::LocalVariableReadNode === last
  local = last.name
  if Prism::LocalVariableWriteNode === first && first.name == local &&
      Prism::IfNode === second && !second.subsequent && second.statements.body.one? &&
      Prism::IfNode === third && !third.subsequent
    write = second.statements.body.first
    return unless Prism::LocalVariableOrWriteNode === write && write.name == local
    find = write.value
    init = first.value
    return unless Prism::CallNode === init && init.name == :find_by &&
      Prism::CallNode === find && init.receiver&.slice == find.receiver&.slice
    recv = find.receiver
    return unless Prism::CallNode === recv && recv.name == :preload && Prism::ConstantReadNode === recv.receiver
    model = recv.receiver.slice
    test = second.predicate
    return unless Prism::CallNode === test && test.safe_navigation? && Prism::InstanceVariableReadNode === test.receiver
    return unless third.predicate.slice == "#{test.receiver.slice} && #{local}"
    guard = third.statements.body.first
    return unless Prism::CallNode === guard && guard.attribute_write? && guard.receiver.slice == local.to_s
    return if third.breadth_first_search { |x| Prism::LocalVariableWriteNode === x || Prism::ReturnNode === x || Prism::BlockNode === x }
    type = "::#{model} | nil"
    needs = ["stable truthy guard receiver after successful safe-navigation test","normal preload and find_by"]
  elsif Prism::IfNode === first && !first.subsequent && first.statements.body.one? &&
        Prism::LocalVariableOrWriteNode === second && second.name == local
    write = first.statements.body.first
    return unless Prism::LocalVariableWriteNode === write && write.name == local
    find = write.value
    init = second.value
    return unless Prism::CallNode === init && init.name == :new && Prism::CallNode === find &&
      init.receiver&.slice == find.receiver&.slice && Prism::KeywordHashNode === init.arguments&.arguments&.first
    recv = find.receiver
    return unless Prism::CallNode === recv && recv.receiver&.slice == "current_user"
    owner = external["User"]
    return unless owner && models.dig("User","source_sha") == owner["sha"]
    model = owner["associations"][recv.name.to_s]
    binding = owner["methods"][recv.name.to_s]
    return unless model && binding && binding["owner"] == "User::GeneratedAssociationMethods" && binding["sha"]
    guard = third
    return unless Prism::CallNode === guard && guard.name == :update && guard.receiver&.slice == local.to_s
    needs = ["ordinary current_user is User on successful association access",binding,"keyword collection.new creates one record"]
    type = "::#{model}"
  else
    return
  end
  return unless find.name == :find && !find.block && !find.safe_navigation? &&
    find.arguments&.arguments&.one? && find.arguments.arguments.first.slice.match?(/\Aparams\[:\w+\]\z/)
  return if guard.safe_navigation? || guard.block || Array.method_defined?(guard.name)
  return unless models.dig(model,"primary_key").is_a?(String)
  {type:,model:,gate:guard.name,sites:[find,guard,last].map { _1.location.start_offset },
   needs:needs+["standard scalar/array find","ordinary Array rejects #{guard.name}, no rescue","stable locals","no custom dispatch"],
   source_sha:models[model]["source_sha"],without_gate:"untyped"}
end

root,out,saved,peer = ARGV
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
models = facts["models"].filter_map do |m|
  next unless m["path"] && File.file?("#{root}/#{m['path']}")
  sha = Digest::SHA256.file("#{root}/#{m['path']}").hexdigest
  [m["name"],m.merge("source_sha"=>sha)] if facts.dig("inputs","files",m["path"]) == sha
end.to_h
external = JSON.parse(File.read(peer))
prefix = "#{out}/#{File.basename(saved)}-full"
rows = JSON.parse(File.read(prefix+".json"))
added = rows.filter_map do |r|
  next unless r["status"] == "unknown" && !r["unsupported"]
  src = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  proof = match_gate(node,models,external)
  next unless proof
  r.slice("name","owner","file","path","sha","byte").merge(proof:)
end
added.group_by { _1["file"] }.each do |file,group|
  path = "#{prefix}/#{file}"
  src = File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{file}")
  group.each do |r|
    pattern = /^(  (?:private )?def #{Regexp.escape(r["name"])}: .* -> )untyped$/
    raise unless src.scan(pattern).one?
    src.sub!(pattern) { "#{$1}(#{r[:proof][:type]})" }
  end
  RBS::Parser.parse_signature(src)
  dest = "#{prefix}-gate/#{file}"
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,src)
end
p added.map { [_1["owner"],_1["name"],_1[:proof][:type]] }
File.write(prefix+"-gate.json",JSON.pretty_generate({added:,accepted:false}))
