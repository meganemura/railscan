require_relative "forward_catalog"
input,out=ARGV
data=JSON.parse(pin(input,"9ed35d3ab69eb9072435873d23ee8d5f17ef3081f2a27bec356ed347fc987f32"))
def lower(source)
  parsed=Prism.parse(source)
  raise unless parsed.success?
  parsed.value.statements.body.map do |n|
    case n
    when Prism::ConstantWriteNode
      raise unless Prism::ConstantReadNode===n.value
      {copy:{dst:n.name.to_s,src:n.value.name.to_s}}
    when Prism::CallNode
      raise unless n.name==:class_eval && Prism::ConstantReadNode===n.receiver &&
        !n.arguments && !n.safe_navigation? && Prism::BlockNode===n.block && !n.block.parameters
      block=n.block.body
      raise unless Prism::StatementsNode===block && block.body.one?
      d=block.body.first
      raise unless Prism::DefNode===d && !d.receiver && !d.parameters && d.body.slice==":changed"
      {edit:{receiver:n.receiver.name.to_s,name:d.name.to_s}}
    else
      raise n.type.to_s
    end
  end
end
def depends(name)
  extra=case name
        when "update!" then %w[assign_attributes save!]
        when "update" then %w[assign_attributes save]
        when "toggle!" then %w[toggle update_attribute save]
        else []
        end
  extra+[name]+%w[with_transaction_returning_status implicit_persistence_transaction create_or_update]
end
def lost(data,host,name)
  data.fetch("candidates").filter_map do |q|
    next if host && !q["hosts"].include?(host)
    q["key"] if !name || depends(q["name"]).include?(name)
  end
end
names=%w[save! save update! toggle! with_transaction_returning_status]
trials=names.flat_map do |name|
  ["AliasHost=Book","Middle=Page;AliasHost=Middle","AliasHost=Unknown"].map do |start|
    source="#{start};AliasHost.class_eval { def #{name} = :changed }"
    ops=lower(source)
    # Evaluate only fixed, locally generated controls in fresh anonymous classes.
    scope=Module.new
    classes=%w[Book Page].to_h do |k|
      cls=Class.new
      cls.define_method(name){true}
      scope.const_set(k,cls)
      [k,cls]
    end
    scope.const_set(:Unknown,classes.fetch("Page"))
    scope.module_eval(source)
    changed=classes.keys.select{|k|classes.fetch(k).new.public_send(name)==:changed}
    raise unless changed.one?
    host=start.end_with?("Unknown") ? nil : changed.first
    {ops:,source:,changed:,lost:lost(data,host,name)}
  end
end
trials << {ops:[{copy:{dst:"AliasHost",src:"Book"}},{copy:{dst:"AliasHost",src:"Page"}},
  {edit:{receiver:"AliasHost",name:"save!"}}],lost:lost(data,"Page","save!")}
trials << {ops:[{forget:{dst:"Book"}},{edit:{receiver:"Book",name:nil}}],lost:lost(data,nil,nil)}
trials << {ops:[{edit:{receiver:"Page",name:nil}}],lost:lost(data,"Page",nil)}
trials << {ops:[{copy:{dst:"Book",src:"Page"}}],lost:lost(data,"Book",nil)}
File.write(out,JSON.generate(trials))
