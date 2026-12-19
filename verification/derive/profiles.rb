# frozen_string_literal: true

module Profiles
  def aggregate(row)
    m = /\Awhere\(\w+: "[^"]+"\)\.sum\(:(\w+)\)\z/.match(row[:body])
    return unless m
    assocs = @models.values.flat_map { _1["associations"] }.select do |a|
      a["collection"] && !a["held"] && Array(a["extensions"]).include?(row[:key].first.delete_prefix("::"))
    end
    return unless assocs.map { _1.fetch_values("name","model") }.uniq.one?
    target = assocs.first.fetch("model")
    type = persisted_type(target,m[1])
    return unless type && @rows.any? { _1[:key] == [type+"::Type",:instance,:type] && _1[:body] == ":integer" }
    add(row,-1,"column",["association extension/#{target}/#{assocs.first["name"]}",
      "schema/#{target}/#{m[1]}","codec/#{type}::Type","ordinary ungrouped relation",
      "unsaved association returns literal 0","otherwise sum casts integer or empty zero via attribute deserializer"],type,["sumCast"])
  end

  def profiles(row)
    aggregate(row)
    owner,_,name = row[:key]
    args = row[:params]
    text = row[:body]
    if args.one?
      arg = Regexp.escape(args.first)
      fmt = /\Aformat\("%d [^%"]+", #{arg}\)\z/
      helper = @rows.select { _1[:body]&.match?(fmt) && _1[:params] == args }
      if helper.one? && (text.match?(fmt) || text.include?('#{' + helper.first[:key].last.to_s + "(#{args.first})}"))
        add(row,0,"input",["input profile/%d integer format","unambiguous helper dispatch",
          "source/#{helper.first[:sha]}"],"::Integer",["forward"])
      elsif text.match?(/\Aself\.\w+ = Integer\(#{arg}, exception: false\) \|\| 0\z/)
        add(row,0,"input",["input profile/Kernel.Integer textual conversion"],"::String")
      end
    end
    if (m = /\Aupdate!\((\w+): \[(\w+), (\w+)\]\.compact\.join\("[^"]*"\)\)/.match(text)) &&
        args.take(2) == [m[3],"#{m[2]} = nil"] &&
        @models[owner.delete_prefix("::")]&.fetch("attributes")&.any? { _1["name"] == m[1] && _1["reads"] == "::String" }
      deps = ["input profile/text fragments before compact.join","schema/#{owner}/#{m[1]}"]
      add(row,0,"input",deps,"::String")
      add(row,1,"input",deps,"::String",["nullable"])
    end
    if text == "new(base)" && args == ["base"] &&
        @sources.include?("ActiveModel::Errors.singleton_class.prepend #{owner.delete_prefix("::")}")
      add(row,0,"input",["input profile/ActiveModel Errors base is AR instance","ActiveModel Errors initialize"],"::ActiveRecord::Base")
    end
    if (read = /\A(\w+)&\.(\w+)\z/.match(text)) &&
        @sources.include?("class #{owner.delete_prefix("::")} < ActiveSupport::CurrentAttributes") &&
        File.read("#{@root}/#{row[:path]}").lines.any? { _1.strip == "attribute :#{read[1]}" }
      providers = @models.select { |_,m| m["attributes"].any? { _1["name"] == read[2] && _1["reads"] } }
      if providers.one? && providers.keys.first.downcase == read[1]
        model = providers.keys.first
        deps = ["CurrentAttributes/#{read[1]}","all writes nil or ordinary persisted AR model in boot catalogue",
          "unique schema reader/#{model}/#{read[2]}","no reader override","nil safe navigation"]
        add(row,-1,"column",deps,persisted_type(model,read[2]),["nullable"])
      end
    end
    data = @sources.scan(/^class (\w+) < Data\.define\(:(\w+), :(\w+)\)$/)
    if name == :initialize && text == "super" && data.any? { |k,a,b| "::#{k}" == owner &&
        args.first == "#{a}:" && args.last.match?(/\A#{b}: :\w+\z/) &&
        @rows.any? { _1[:key].first == owner && _1[:body]&.match?(/\A#{a} > \d+\z/) } }
      add(row,0,"input",["input profile/ordinary ordered integer or float","Data reader compared with integer"],"(::Integer | ::Float)")
      add(row,1,"input",["input profile/Data symbolic keyword default"],"::Symbol")
    end
    members = @rows.select { _1[:key].first == owner }.to_h { [_1[:key].last,_1] }
    rate = members[:rate]
    return unless rate && rate[:body].match?(/\ARATES\.fetch\(carrier\) \* \(zone == :\w+ \? \d+ : \d+\) \* \(@express \? \d+ : \d+\)\z/) &&
      File.read("#{@root}/#{rate[:path]}").lines.grep(/^\s*RATES = \{ "[^"]+" => \d+(, "[^"]+" => \d+)* \}\.freeze$/).one? &&
      members[:initialize]&.dig(:body)&.split(/\s*\n\s*/) == ["@parcel = parcel","@carrier = carrier","@express = express"] &&
      members[:cheapest]&.dig(:body) == "carriers.map { new(parcel, _1) }.min_by { _1.price(zone: parcel.zone) }"
    deps = ["input profile/frozen string-key integer rates","source/#{rate[:sha]}",
      "stock Hash fetch or raise","stable constructor readers","ordinary dispatch through prepend"]
    providers = data.select { _1.last == "zone" }
    case name
    when :cheapest, :initialize
      if providers.one?
        add(row,0,"input",deps+["input profile/unique Data provider of zone"],"::"+providers.first.first)
      end
      if name == :cheapest && args.last == "carriers = RATES.keys"
        add(row,1,"input",deps,"::String",["array"])
      elsif name == :initialize && args.last == "express: false"
        add(row,1,"input",deps,"::String")
        add(row,2,"input",deps+["boolean flag used in rate"],"bool")
      end
    when :rate
      add(row,0,"input",deps+["symbol switch"],"::Symbol")
    when :price
      return unless args == ["*extras","zone:","insured: false","**surcharges","&adjust"] &&
        text.strip.split(/\s*\n\s*/) == ["base = rate(zone) + extras.sum + surcharges.values.sum + (insured ? 100 : 0)",
          "adjust ? adjust.call(base) : base"]
      add(row,1,"input",deps+["symbol switch"],"::Symbol",["forward"])
      [0,3].each { add(row,_1,"input",deps+["input profile/integer additive amounts"],"::Integer") }
      joint = deps+["input profile/integer additive amounts","symbol switch","input profile/boolean keyword used as flag",
        "boolean default/insured","api/input","Integer sums and addition included in Numeric",
        "api/optionalAdjust","api/adjusted","ordinary block accepts Numeric and returns method parameter A"]
      add(row,4,"optionalAdjust",joint)
      add(row,-1,"adjusted",joint)
    end
  end
end
