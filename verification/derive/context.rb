# frozen_string_literal: true

module Context
  require_relative "contracts"
  include Contracts
  require_relative "profiles"
  include Profiles
  require_relative "protocol"
  include Protocol
  require_relative "pair"
  include Pair
  def catalogue
    @catalogue ||= @models.map do |model,m|
      keys = m["associations"].filter_map do |a|
        "many/#{a["name"]}/#{a["model"]}" if a["collection"] && !a["held"]
      end
      keys += m["attributes"].map { "read/#{_1["name"]}" }
      {name:"::#{model}",capabilities:keys + ["model/#{model}"]}
    end
  end

  def many(name)
    targets = @models.values.flat_map { _1["associations"] }.filter_map do |a|
      a["model"] if a["collection"] && !a["held"] && a["name"] == name
    end.uniq
    targets.first if targets.one?
  end

  def domain(row, slot, wanted, evidence)
    return if wanted.empty?
    id = [row[:path],row[:site][1],slot].join("@")
    return if @plans.key?(id)
    add(row,slot,"receiverSet",evidence+["closed AR association/field receiver universe",*wanted])
    @plans.fetch(id).merge!(models:catalogue,wanted:wanted)
  end

  def persisted_type(table, key)
    attr = @models.fetch(table)["attributes"].find { _1["name"] == key }
    return unless attr
    return attr["reads"] if attr["reads"]
    # Recover a wrapper from its normal deserializer, not from the name
    # of the field. Nullability of that column is applied by the caller.
    type = "::#{attr["type"]}"
    des = @rows.find { _1[:key] == [type,:instance,:deserialize] }
    m = /\A(\w+)\.nil\? \? nil : (\w+)\.new\(Integer\(\1\)\)\z/.match(des&.dig(:body).to_s)
    "::#{m[2]}" if m
  end

  def receiver(row)
    owner,_,name = row[:key]
    text = row[:body]
    if name == :initialize && (m = /\A(@\w+) = (\w+)\z/.match(text)) && row[:params] == [m[2]]
      ivar = m[1]
      others = @rows.select { _1[:key].first == owner && _1[:body]&.include?(ivar) && _1 != row }
      demands = []
      others.each do |r|
        r[:body].scan(/#{ivar}\.(\w+)/).flatten.uniq.each do |call|
          if (model = many(call))
            demands << "many/#{call}/#{model}"
          elsif catalogue.any? { _1[:capabilities].include?("read/#{call}") }
            demands << "read/#{call}"
          end
        end
        r[:body].scan(/(\w+)\.where\((\w+): #{ivar}\b/).each do |table,assoc|
          a = @models[table]&.fetch("associations")&.find { _1["name"] == assoc && !_1["collection"] }
          demands << "model/#{a["model"]}" if a && a["model"]
        end
      end
      domain(row,0,demands.uniq,["all receiver uses available","stable/#{owner}/#{ivar}"])
    end
    if (m = /\A(\w+)\.(\w+)\.pluck\(:(\w+)\)\z/.match(text)) && row[:params] == [m[1]] &&
       (target = many(m[2])) && (type = persisted_type(target,m[3]))
      dep = "many/#{m[2]}/#{target}"
      domain(row,0,[dep],["association proxy with pluck"])
      add(row,-1,"column",[dep,"schema/#{target}/#{m[3]}","pluck one non-null column"],type,["array"]) if
        @models[target]["attributes"].any? { _1["name"] == m[3] && !_1["null"] }
    end
    if (m = /\A(@\w+)\.(\w+)\.(where|maximum)\((.+)\)\z/.match(text)) && (model = many(m[2]))
      deps = ["stable/#{owner}/#{m[1]}","many/#{m[2]}/#{model}","ordinary ungrouped relation"]
      if m[3] == "where"
        add(row,-1,"associationTarget",deps+["ActiveRecord where"],"::#{model}",["relation"])
      elsif (t = persisted_type(model,m[4].delete_prefix(":")))
        add(row,-1,"column",deps+["maximum uses model deserializer","empty input possible","schema/#{model}/#{m[4]}"],t,["nullable"])
      end
    end
    if (m = /\A(@\w+)\.(\w+)\z/.match(text))
      hits = catalogue.select { _1[:capabilities].include?("read/#{m[2]}") }
      if hits.one?
        model = hits.first[:name].delete_prefix("::")
        type = persisted_type(model,m[2])
        deps = ["stable/#{owner}/#{m[1]}","read/#{m[2]}","persisted non-null #{model}","standard model read"]
        if type && @models[model]["attributes"].any? { _1["name"] == m[2] && !_1["null"] }
          add(row,-1,"column",deps,type)
        end
      end
    end
  end

  def assignment(row)
    # A straight-line constructor followed by an association constructor.
    text = row[:body]
    first = /\A(\w+) = (@\w+)\.(\w+)\.create!\(([^()]+)\)/.match(text)
    return unless first && text.lines.last.strip == first[1]
    parent = many(first[3])
    return unless parent
    dep = ["many/#{first[3]}/#{parent}","stable/#{row[:key].first}/#{first[2]}",
      "stock create! returns receiver model","straight-line single assignment","attribute input contract"]
    return unless text.scan(/^\s*#{first[1]}\s*=/).length == 1 && !text.match?(/\b(return|rescue|ensure|if|unless|break)\b/)
    add(row,-1,"associationTarget",dep,"::#{parent}")
    writes = [[parent,first[4]]]
    text.scan(/#{first[1]}\.(\w+)\.create!\(([^()]+)\)/).each do |association,fields|
      model = many(association)
      writes << [model,fields] if model
    end
    row[:params].each_with_index do |arg,i|
      types = []
      evidence = []
      writes.each do |model,pairs|
        pairs.scan(/(\w+): (\w+)(?:,|$)/).each do |col,v|
          next unless v == arg
          attr = @models.fetch(model)["attributes"].find { _1["name"] == col }
          next unless attr
          evidence << "schema/#{model}/#{col}"
          type = attr["writes"]
          if type.nil? && (wrapper = persisted_type(model,col))
            cast = @rows.find { _1[:key] == ["::#{attr["type"]}",:instance,:cast] }
            if cast && cast[:body].include?("when Integer then #{wrapper.delete_prefix("::")}.new(")
              type = "(#{wrapper} | ::Integer)"
              evidence << "wrapper cast/#{cast[:sha]}"
            end
          end
          types << type
        end
      end
      add(row,i,"input",dep+evidence,types.first,["forward"]) if types.uniq.one? && types.first
    end
  end

  def context(row)
    receiver(row)
    assignment(row)
    route_domain(row)
    codecs(row)
    booleans(row)
    expression(row)
    profiles(row)
    protocol(row)
    pair(row)
  end
end
