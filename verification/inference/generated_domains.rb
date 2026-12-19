# frozen_string_literal: true

# Two generated receiver families. Both require a caller-supplied domain.
module GeneratedDomains
  def generated_flows
    facts = JSON.parse(File.read("#{@root}/.sigfactory/facts.json"))
    index = Inventory.index(@source)
    rows.each do |r|
      next unless r[:types] == ["untyped"] && r[:key][1] == :instance
      owner = r[:key].first
      ns = facts["namespaces"].find { "::#{_1['name']}" == owner }
      next unless ns
      if ns["superclass"] == "ActiveSupport::CurrentAttributes"
        current_reader(r,ns,index,facts["models"])
      elsif ns.dig("record","kind") == "struct" && !ENV["NO_STRUCT"]
        struct_projection(r,ns,index)
      end
    end
  end

  def current_reader(r,ns,index,models)
    expr = /\A(\w+)&\.(\w+)\z/.match(r[:body].to_s)
    return unless expr
    attr, selector = expr.captures
    generated = ns["generated_methods"].map { _1.values_at("name","singleton") }
    return unless [attr,attr+"="].product([true,false]).all? { generated.include?(_1) }
    candidates = models.select { |m| m["attributes"].any? { _1["name"] == selector } }
    return unless candidates.one?
    model = candidates.first
    field = model["attributes"].find { _1["name"] == selector }
    type = field["reads"]
    return unless type && type.match?(/\A::[A-Z]\w*(::\w+)*\z/)
    evidence = [r[:sha],model["table"],field,generated,
                "CurrentAttributes resets to nil and forwards singleton calls",
                "all values supplied to current attributes are nil or booted records with this column",
                "column reader follows the generated model signature"]
    owner,_,name = r[:key]
    [:instance,:singleton].each do |kind|
      [attr,attr+"=",name.to_s].each do |n|
        entries = index[[owner,kind,n.to_sym]]
        next unless entries&.one?
        file,method = entries.first
        next unless file == r[:file] && method.overloads.one?
        f = method.overloads.first.method_type.type
        if n == attr+"="
          change(r,f.required_positionals.fetch(0).type.location,"::#{model['name']}?","request input",evidence)
          # The generated writer's return is not required by the projection.
          next
        end
        answer = n == attr ? "::#{model['name']}?" : "#{type}?"
        change(r,f.return_type.location,answer,"nullable current reader",evidence)
      end
    end
  end

  def struct_projection(r,ns,index)
    fields = ns.dig("record","fields")
    body = r[:node].body
    return unless body.is_a?(Prism::StatementsNode) && body.body.one?
    array = body.body.first
    return unless array.is_a?(Prism::ArrayNode) && array.elements.any?
    return unless array.elements.all? { _1.is_a?(Prism::CallNode) && fields.include?(_1.slice) && !_1.receiver }
    owner = r[:key].first
    text = File.read(File.join(@source,r[:file]))
    head = "class #{owner} < ::Struct[untyped]"
    return unless text.lines.count { _1.strip == head } == 1
    return if deps.any? { _1[:id].first.first == owner }
    evidence = [r[:sha],ns["record"],"shared invariant element domain across all writes including []=, untouched fields nil",
                "constructor and inherited APIs respect this domain; no other instantiations of the old raw signature"]
    specs = []
    fields.each do |field|
      [field,field+"="].each do |name|
        entries = index[[owner,:instance,name.to_sym]]
        return unless entries&.one? && entries.first.first == r[:file]
        mt = entries.first.last.overloads
        return unless mt.one?
        f = mt.first.method_type.type
        specs << f.return_type.location
        specs << f.required_positionals.fetch(0).type.location if name.end_with?("=")
      end
    end
    return unless specs.all? { _1.source == "untyped" }
    replacements = []
    [:new,:[]].each do |ctor|
      entries = index[[owner,:singleton,ctor]]
      return unless entries&.one? && entries.first.first == r[:file]
      entries.first.last.overloads.each do |m|
        loc = m.method_type.location
        return unless loc.source.end_with?(" -> instance") && loc.source.scan(/\buntyped\b/).size == fields.size + 1 &&
                      loc.source.include?("?{ (?) -> untyped }")
        args, rest = loc.source.split("?{",2)
        value = "[T] " + args.gsub(/\buntyped\b/,"T") + "?{" + rest.sub(/instance\z/,"#{owner}[T]")
        replacements << [loc.start_pos,loc.end_pos,loc.source,value]
      end
    end
    pos = text.index(head)
    changes[r[:file]] << [pos,pos+head.size,head,"class #{owner}[E] < ::Struct[E?]"]
    changes[r[:file]].concat(replacements)
    specs.each { change(r,_1,"E?","mutable field",evidence) }
    tuple = "[" + Array.new(array.elements.size,"E?").join(", ") + "]"
    change(r,r[:member].overloads.first.method_type.type.return_type.location,tuple,"ordered projection",evidence)
  end
end
