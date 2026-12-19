require "prism"
require "json"
require "digest"
root,ledger=ARGV
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb")
rows=JSON.parse(File.read(ledger)).fetch("sites")
def scalar(n)
  case n
  when Prism::StringNode,Prism::InterpolatedStringNode then [:string]
  when Prism::IntegerNode then [:integer]
  when Prism::NilNode then [:nil]
  when Prism::ConstantReadNode
    raise unless n.name==:REDIRECT_URI
    [:constant_string]
  when Prism::CallNode
    raise unless n.name==:first && n.receiver.name==:redirect_uris
    [:reader_string,:nil]
  else raise n.type.to_s
  end
end
def types(n)
  case n
  when Prism::ArrayNode then [:array,*n.elements.flat_map { |v| scalar(v) }]
  when Prism::ConstantReadNode
    raise unless n.name==:REDIRECT_URIS
    [:constant_array]
  else scalar(n)
  end
end
arms=[]
rows.group_by(&:first).each do |path,sites|
  tree=Prism.parse_file(root+"/"+path)
  stack=[[tree.value,{}]]
  checked=[]
  until stack.empty?
    n,env=stack.pop
    if Prism::CallNode===n && n.name==:each && Prism::ArrayNode===n.receiver && Prism::BlockNode===n.block
      arg=n.block.parameters&.parameters&.requireds&.first
      env=env.merge(arg.name=>n.receiver.elements) if Prism::RequiredParameterNode===arg
    end
    n.compact_child_nodes.each { |child| stack<<[child,env] }
    next unless Prism::CallNode===n && n.name==:serve_metadata_document
    checked<<n.location.start_line
    n.arguments.arguments.last.elements.each do |p|
      if Prism::AssocSplatNode===p
        env.fetch(p.value.name).each do |h|
          raise unless Prism::HashNode===h
          h.elements.each { |a| arms.concat(types(a.value)) }
        end
      elsif !%w[body code].include?(p.key.unescaped)
        v=p.value
        (Prism::LocalVariableReadNode===v ? env.fetch(v.name) : [v]).each { |x| arms.concat(types(x)) }
      end
    end
  end
  raise unless checked.sort==sites.map { |s| s[1] }.sort
end
puts JSON.generate(ledger:Digest::SHA256.file(ledger).hexdigest,counts:arms.tally)
