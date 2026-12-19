# frozen_string_literal: true

module NullableReader
  module_function

  def solve(root,rows,spaces,index,fields,positions,bodies)
    updates = {}
    evidence = []
    fields.each do |(owner,kind,field),domain|
      next unless kind == :ivar && domain.end_with?("?")
      local = rows.select { _1[:key].take(2) == [owner,:instance] }
      ctor = local.find { _1[:key].last == :initialize }
      next unless ctor
      reader = field.to_s.delete_prefix("@").to_sym
      next if local.any? { _1[:key].last == reader }
      members = index[[owner,:instance,reader]]
      next unless members.one? && members.first.last.overloads.one?
      fn = members.first.last.overloads.first.method_type.type
      next unless fn.return_type.to_s == "untyped" && fn.required_positionals.empty? && fn.required_keywords.empty?
      ns = spaces.fetch(owner.delete_prefix("::"))
      next unless ns.one? && ns.first["defined_methods"].one? { !_1["singleton"] && _1["name"] == reader.to_s && _1["parameters"] == [] }
      path = ctor[:path]
      cls = Prism.parse_file(File.join(root,path)).value.statements.body.grep(Prism::ClassNode).select { "::#{_1.constant_path.slice}" == owner }
      next unless cls.one? && Prism::StatementsNode === cls.first.body
      sites = cls.first.body.body.grep(Prism::CallNode).select do |n|
        n.name == :attr_reader && !n.receiver && n.arguments&.arguments&.any? { Prism::SymbolNode === _1 && _1.unescaped == reader.to_s }
      end
      next unless sites.one? && ArrayReader.reached?(positions,path,sites.first,"::Module#attr_reader")
      # Without a receiver invariant a plain chained call can see nil.
      # Retain the nullable field proof, but keep this reader out of RBS.
      usages = local.map { _1[:node] }
      usages.each { usages.concat(_1.compact_child_nodes) }
      raw = usages.grep(Prism::CallNode).select do |n|
        r = n.receiver
        comparison = ENV["OPTION_COMPARE"] == "1" && domain.start_with?("(:") &&
          n.name == :== && !n.block && n.arguments&.arguments&.one? && Prism::SymbolNode === n.arguments.arguments.first
        !comparison && !n.safe_navigation? && Prism::CallNode === r && !r.receiver && r.name == reader
      end
      if !raw.empty? && ENV["NULLABLE_READER"] != "probe"
        evidence << {owner:,field:,domain:,reader:,path:,sha:ctor[:sha],
          held:"unguarded receiver",uses:raw.map { [_1.location.start_offset,_1.slice] }}
        next
      end
      updates[[owner,:reader,reader]] = domain
      evidence << {owner:,field:,domain:,reader:,path:,sha:ctor[:sha],site:sites.first.location.start_offset,
        requires:"ordinary attr_reader, no replacement or hidden writes, nullable before initialization"}
      local.each do |row|
        body = row[:node].body
        next unless row[:types] == ["untyped"] && Prism::StatementsNode === body && body.body.one?
        call = body.body.first
        next unless Prism::CallNode === call && !call.arguments && !call.block
        recv = call.safe_navigation? ? call.receiver : call
        next unless Prism::CallNode === recv && recv.name == reader && !recv.receiver && !recv.arguments && !recv.block
        next unless ArrayReader.reached?(positions,row[:path],recv,"#{owner}##{reader}")
        name = row[:key].last
        hits = bodies.select { _1.owner == owner && !_1.singleton && _1.name == name.to_s && _1.path == row[:path] && _1.line == row[:site].first }
        next unless hits.one? && hits.first.returns.empty?
        t = hits.first.body.to_s
        next unless t.match?(/\A\(::[\w:]+(?:\[::[\w:]+\])? \| nil\)\z/) && Inventory.concrete?(t)
        updates[[owner,:return,name]] = t
        (evidence.last[:uses] ||= []) << hits.first.to_h
      end
    end
    [updates,evidence]
  end
end
