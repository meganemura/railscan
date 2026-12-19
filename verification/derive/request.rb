# frozen_string_literal: true
require_relative "inventory"
require "open3"

module RequestShape
  module_function
  def call?(n,name)
    Prism::CallNode === n && n.name == name && !n.block && !n.safe_navigation?
  end
  def params?(n)
    call?(n,:params) && !n.receiver && !n.arguments
  end
  def key_list?(n)
    Prism::KeywordHashNode === n && n.elements.one? && n.elements.all? do |a|
      Prism::AssocNode === a && Prism::SymbolNode === a.key &&
        Prism::ArrayNode === a.value && a.value.elements.all? { Prism::SymbolNode === _1 }
    end
  end
  def expression(node)
    if Prism::InstanceVariableOrWriteNode === node
      inner = expression(node.value)
      return ["memo",*inner] if inner
    end
    return unless Prism::CallNode === node
    args = node.arguments&.arguments || []
    if call?(node,:expect) && params?(node.receiver) && args.one? && key_list?(args.first) &&
        !args.first.elements.first.value.elements.empty?
      return ["expectHash"]
    end
    if call?(node,:merge) && args.one? && Prism::KeywordHashNode === args.first
      inner = expression(node.receiver)
      return ["merge",*inner] if inner
    end
    return unless call?(node,:permit) && args.any?
    return unless args.all? { |a| Prism::SymbolNode === a || key_list?(a) ||
      (Prism::IfNode === a && a.slice.match?(/\A@\w+\.\w+\? \? :\w+ : nil\z/)) }
    parent = node.receiver
    return ["permit"] if params?(parent)
    return unless call?(parent,:require) && params?(parent.receiver)
    keys = parent.arguments&.arguments || []
    ["require","permit"] if keys.one? && Prism::SymbolNode === keys.first
  end
  def lower(body)
    return unless Prism::StatementsNode === body
    # No explicit return, block body, escape or additional local write.
    safe = %i[call_node arguments_node statements_node keyword_hash_node assoc_node
      symbol_node array_node if_node else_node instance_variable_read_node nil_node
      constant_read_node or_node block_argument_node true_node false_node local_variable_read_node]
    head,*rest = body.body
    if rest.empty?
      return if body.breadth_first_search { |n| !safe.include?(n.type) && !n.equal?(head) }
      return expression(head)
    end
    last = rest.pop
    return unless Prism::LocalVariableWriteNode === head && Prism::LocalVariableReadNode === last &&
      head.name == last.name && last.depth.zero?
    return if [head.value,*rest].any? { |x| x.breadth_first_search { |n| !safe.include?(n.type) } }
    return unless rest.all? { |n| Prism::CallNode === n && [:[]=,:strip!].include?(n.name) }
    inner = expression(head.value)
    ["local",*inner] if inner
  end
end

if $PROGRAM_NAME == __FILE__
  root,out = ARGV
  all = Inventory.sources(root)
  counts = all.map { _1[:key] }.tally
  controllers = all.select { _1[:path].start_with?("app/controllers/") }
  plans = controllers.filter_map do |r|
    next unless r[:params].empty? && r[:key][1] == :instance && counts[r[:key]] == 1
    ops = RequestShape.lower(r[:node].body)
    next unless ops
    lines = File.readlines("#{root}/#{r[:path]}").take(r[:site].first-1)
    next unless lines.grep(/^  (private|public|protected)\s*$/).last&.strip == "private"
    r.slice(:path,:sha,:key,:site).merge(ops:ops)
  end
  Dir.mkdir(out)
  stages = {plain:%w[permit require],expect:%w[permit require expectHash],
    merge:%w[permit require expectHash merge],local:%w[permit require expectHash merge local],
    memo:%w[permit require expectHash merge local memo],
    withdrawn:%w[require expectHash merge local memo]}
  queries = stages.flat_map do |stage,available|
    plans.map { |p| {ops:p[:ops],available:available,memoOK:stage==:memo} }
  end
  path = "#{out}/queries.json"
  File.write(path,JSON.generate(queries))
  log,ok = Open3.capture2("lean","--run","#{__dir__}/Params.lean",path)
  raise log unless ok.success?
  answers = JSON.parse(log.lines.last)
  raise unless answers.size == queries.size
  stats = {}
  stages.keys.zip(answers.each_slice(plans.size)).each do |stage,types|
    selected = plans.zip(types).select { |_,t| t }
    text = selected.map do |p,t|
      owner,_,name = p[:key]
      "class #{owner}\n  private def #{name}: () -> #{t}\nend\n"
    end.join
    decls = RBS::Parser.parse_signature(text).last
    raise unless decls.size == selected.size
    decls.zip(selected).each do |d,(p,t)|
      m = d.members.fetch(0)
      raise unless [d.name.to_s,m.kind,m.name] == p[:key] && m.visibility == :private &&
        m.overloads.one? && m.overloads.first.method_type.type.return_type.to_s == t
    end
    File.write("#{out}/#{stage}.rbs",text)
    stats[stage] = selected.size
  end
  summary = {app:all.size,slots:all.sum { _1[:params].size+1 },controllers:controllers.size,
    controller_slots:controllers.sum { _1[:params].size+1 },
    params:controllers.count { _1[:key].last.to_s.end_with?("_params") },stages:stats}
  p summary
  File.write("#{out}/plans.json",JSON.pretty_generate(verified:false,summary:summary,plans:plans,
    inventory:all.map { _1.slice(:key,:path,:site,:sha,:params) }))
end
