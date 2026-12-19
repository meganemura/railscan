require_relative "exits"
root,out = ARGV
Dir.mkdir(out)
rows = []
nodes = []
Dir.glob("#{root}/app/controllers/**/*.rb").sort.each do |file|
  src = File.binread(file)
  parsed = Prism.parse(src)
  raise file unless parsed.success?
  walk = lambda do |node,owner,blocked|
    case node
    when Prism::ModuleNode,Prism::ClassNode
      raw = node.constant_path.slice
      owner = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
    when Prism::DefNode
      nodes << node
      results = Exits.new(expand:false).result(node)
      deps = (Exits::API.keys + Exits::BACK).select { |sym| node.breadth_first_search { |x| Prism::CallNode === x && !x.receiver && x.name == sym } }
      unsupported = blocked || !owner || node.receiver || node.parameters || !/\A[a-z_]\w*[?!]?\z/.match?(node.name.to_s)
      rows << results.merge(path:file.delete_prefix(root+"/"),sha:Digest::SHA256.hexdigest(src),
        byte:node.name_loc.start_offset,line:node.location.start_line,owner:owner,name:node.name,
        apis:deps,instance:!blocked && !node.receiver && !!owner,unsupported:!!unsupported,baseline:Exits.new(simple:true).result(node)[:type],
        without_render:Exits.new(off:[:render]).result(node)[:type],
        without_api:Exits.new(off:Exits::API.keys).result(node)[:type],accepted:false)
      blocked = true
    when Prism::BlockNode,Prism::SingletonClassNode
      blocked = true
    end
    node.compact_child_nodes.each { walk.call(_1,owner,blocked) }
  end
  walk.call(parsed.value,nil,false)
end
counts = rows.map { _1.values_at(:owner,:name) }.tally
# First solve independent bodies, then re-evaluate callers with those
# summaries. Never use a previous run as a seed. Exclude default argument
# control, multiple definitions, and singleton methods from helper inputs.
[[:full,[]],[:without_render,[:render]],[:without_back,Exits::BACK],[:without_api,Exits::API.keys + Exits::BACK]].each do |label,off|
  summaries = Hash.new { |h,k| h[k] = {} }
  loop do
    grew = false
    rows.zip(nodes).each do |r,node|
      owner,name = r.values_at(:owner,:name)
      result = Exits.new(off:off,helpers:summaries[owner]).result(node)
      if label == :full
        r[:local] = r[:type] unless r.key?(:local)
        r.merge!(result)
      else
        r[label] = result[:type]
      end
      next unless result[:type] && r[:instance] && counts[[owner,name]] == 1
      next if node.parameters&.breadth_first_search { |n| Prism::ReturnNode === n }
      next if summaries[owner].key?(name)
      summaries[owner][name] = {id:"helper/#{r[:path]}@#{r[:sha]}@#{r[:byte]}",types:result[:type].split(" | ")}
      grew = true
    end
    break unless grew
  end
end
eligible = rows.select { !_1[:unsupported] && counts[_1.values_at(:owner,:name)] == 1 && _1[:apis].any? }
typed = eligible.select { _1[:type] }
fragments = typed.map do |r|
  t = r[:type]
  decl = "def #{r[:name]}: () ?{ (?) -> untyped } -> #{t.include?(" | ") ? "(#{t})" : t}"
  RBS::Parser.parse_signature("class Example\n  #{decl}\nend\n")
  r.slice(:path,:sha,:byte,:line,:owner,:name).merge(decl:decl,accepted:false)
end
summary = {all:rows.size,api:rows.count { _1[:apis].any? },eligible:eligible.size,
  simple:eligible.count { _1[:baseline] },derived:typed.size,
  local:eligible.count { _1[:local] },control_gain:typed.count { !_1[:baseline] },no_render:eligible.count { _1[:without_render] },
  without_back:eligible.count { _1[:without_back] },no_api:eligible.count { _1[:without_api] },reasons:eligible.filter_map { _1[:reason] }.tally}
puts summary.inspect
File.write("#{out}/members.json",JSON.pretty_generate(fragments))
File.write("#{out}/report.json",JSON.pretty_generate({summary:,rows:,axioms:Exits::API,back:Exits::BACK,
  assumptions:["normal Rails controller dispatch","referer and fallback both dispatch to redirect_to","same-owner summary target and literal version fixed","all dependencies require rebuilding on changes","ordinary Kernel raise/fail","render always returns String including partials",
    "no streaming, custom renderers, control injection or lexical replacements","unknown predicates allow both outcomes"],
  accepted:false}))
