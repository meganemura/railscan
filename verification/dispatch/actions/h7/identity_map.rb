require "prism"
require "rbs"
require "json"
require "digest"
root=ARGV.fetch(0)
proof=[]
paths=Dir["#{root}/sig/sigfactory/*.rbs"]
den=0
paths.each do |path|
  lines=File.readlines(path)
  rows=lines.grep(/def .* -> ::Array\[untyped\]$/).reject{|l|l.include?("forwards_to:")}
  den+=rows.size
  next unless rows.any?{|l|l.include?("def self.")}
  files=Dir["#{root}/app/**/#{File.basename(path,'.rbs')}.rb"]
  next unless files.one?
  source=File.read(files.first)
  tree=Prism.parse(source)
  raise path unless tree.success?
  next unless tree.value.statements.body.one?
  owner=tree.value.statements.body.first
  next unless Prism::ClassNode===owner && owner.superclass&.slice=="ApplicationRecord"
  name=owner.constant_path.slice
  next unless lines.include?("class ::#{name} < ::ApplicationRecord\n")
  owner.body.body.grep(Prism::DefNode).each do |m|
    next unless m.receiver&.slice=="self"
    signature=rows.select{|l|l.include?("def self.#{m.name}: ")}
    next unless signature.one?
    map=m.body&.body&.last
    next unless Prism::CallNode===map && map.name==:map && Prism::BlockNode===map.block
    filter=map.receiver
    next unless Prism::CallNode===filter && filter.name==:select && Prism::BlockNode===filter.block
    order=filter.receiver
    next unless Prism::CallNode===order && order.name==:order
    scope=order.receiver
    next unless Prism::CallNode===scope && scope.receiver&.slice==name && !scope.arguments
    fact=lines.grep(/^  def self\.#{Regexp.escape(scope.name.to_s)}: .* -> ::#{name}::ActiveRecord_Relation$/)
    next unless fact.one?
    params=map.block.parameters&.parameters
    next unless params && params.requireds.one? && params.slice==params.requireds.first.slice
    last=map.block.body.body.last
    next unless Prism::LocalVariableReadNode===last && last.name==params.requireds.first.name && last.depth==0
    reject=m.breadth_first_search do |n|
      [:break_node,:next_node,:return_node,:redo_node,:rescue_node,:ensure_node].include?(n.type) ||
        (n.type.to_s.match?(/local_variable_.*(write|target)_node/) && n.name==last.name) ||
        (Prism::CallNode===n && n.call_operator_loc&.slice=="&.")
    end
    next if reject
    proof<<{method:m.name,owner:name,source:Digest::SHA256.hexdigest(source),fact:fact.first.strip,
      expression:map.slice,exit:last.location.start_offset,verified:false}
    next if ENV["HOLD"]==scope.name.to_s
    lines[lines.index(signature.first)]=signature.first.sub("::Array[untyped]","::Array[::#{name}]")
  end
  RBS::Parser.parse_signature(lines.join)
  File.write(path+".new",lines.join)
  File.rename(path+".new",path)
end
p [den,proof.map{|r|r[:method]}]
File.write("#{root}/identity.json",JSON.pretty_generate({den:,proof:,hold:ENV["HOLD"],requires:%w[scope_fact standard_order select_preserves_elements ordinary_Array_map no_hidden_rebinding stable_dispatch]}))
