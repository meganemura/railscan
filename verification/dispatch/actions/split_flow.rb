require_relative "selection"

class SplitFlow < Selection
  def visit(n)
    if Prism::StatementsNode === n && !@off.include?(:split)
      i = n.body.index do |stmt|
        next false unless Prism::LocalVariableWriteNode === stmt
        call = stmt.value
        Prism::CallNode === call && call.name == :split && !call.safe_navigation? && !call.block &&
          call.arguments&.arguments&.one? && Prism::StringNode === call.arguments.arguments.first &&
          call.receiver.slice.match?(/\Aparams\[:[a-z_]\w*\]\z/)
      end
      if i && i.positive? && i < n.body.size - 1 && !@off.include?(:guard) &&
         string_guard?(n.body[i-1],n.body[i].value.receiver)
        local = n.body[i].name
        tail = n.body.drop(i+1)
        if tail.all? { |x| fallback?(x,local) }
          @pops ||= []
          @pops.concat(tail)
          @trace << ["fresh split",n.body[i].location.start_offset,tail.map { _1.location.start_offset }]
        end
      end
    end
    if @pops&.include?(n)
      return value(n,"::String",["same request key after successful gsub!", "normal String split","fresh Array pop","empty fallback","assignment RHS"])
    end
    super
  end

  def string_guard?(prev,receiver)
    Prism::CallNode === prev && prev.name == :gsub! && !prev.safe_navigation? && !prev.block &&
      prev.receiver&.slice == receiver.slice && prev.arguments&.arguments&.size == 2 &&
      Prism::RegularExpressionNode === prev.arguments.arguments.first &&
      Prism::StringNode === prev.arguments.arguments.last
  end

  def fallback?(stmt,local)
    return false unless Prism::CallNode === stmt && stmt.name == :[]= && !stmt.block && stmt.attribute_write? &&
      stmt.receiver.slice.match?(/\Aparams\[:[a-z_]\w*\]\z/) && stmt.arguments.arguments.size == 2
    key,rhs = stmt.arguments.arguments
    Prism::SymbolNode === key && Prism::OrNode === rhs && rhs.left.slice == "#{local}.pop" &&
      Prism::StringNode === rhs.right
  end
end

root,out = ARGV
read = ->(name) { JSON.parse(File.read("#{out}/#{name}.json")) }
rows = read.call("report")["rows"]
existing = read.call("impact")["base"].to_h.keys + read.call("routes")["added"].to_h.keys +
  %w[memo finders].flat_map { |f| read.call(f)["added"].map { _1.values_at("owner","name") } }
counts = rows.map { _1.values_at("owner","name") }.tally
added = rows.filter_map do |r|
  k = r.values_at("owner","name")
  next if existing.include?(k) || r["unsupported"] || counts[k] != 1
  src = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  plan = SplitFlow.new.result(node)
  next unless plan[:type]
  raise if SplitFlow.new(off:[:split]).result(node)[:type]
  raise if SplitFlow.new(off:[:guard]).result(node)[:type]
  decl = "class #{r['owner']}\n  def #{node.name}: () ?{ (?) -> untyped } -> (#{plan[:type]})\nend\n"
  RBS::Parser.parse_signature(decl)
  r.slice("path","sha","byte","owner","name").merge(plan:,decl:)
end
p added.map { _1[:decl] }
File.write("#{out}/split.json",JSON.pretty_generate({added:,accepted:false,
  assumptions:["stable standard request values, gsub! succeeds only on String","no hidden aliases or local rebinding","ordinary core split and pop"]}))
