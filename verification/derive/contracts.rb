# frozen_string_literal: true

# Input domains are supported protocols, not assertions that every
# external caller obeys the protocol. Name similarity never selects a model.
module Contracts
  def route_domain(row)
    text = row[:body]
    routes = File.read("#{@root}/config/routes.rb")
    routes.scan(/^\s*resources :(\w+)s\b/).flatten.each do |resource|
      model = @models.keys.find { _1.downcase == resource }
      next unless model && @facts["route_helpers"].include?("#{resource}_path")
      # Single, un-nested resource under the normal scalar ID convention.
      next unless routes.lines.grep(/resources :/).one?
      input = "(::String | ::Integer | ::#{model})"
      deps = ["resources/#{resource}","REST positional key or resource model",
        "input profile/scalar or model URL parameter","route/#{Digest::SHA256.hexdigest(routes)}"]
      if (m = /\b#{resource}_(path|url)\((\w+)\)/.match(text)) && row[:params] == [m[2]] &&
          @facts["route_helpers"].include?("#{resource}_#{m[1]}")
        add(row,0,"input",deps,input,["forward"])
      elsif row[:key][2] == :initialize && (m = /\A(@\w+) = (\w+)\z/.match(text)) &&
            @rows.any? { _1[:key].first == row[:key].first && _1[:body] == "#{resource}_path(#{m[1]})" }
        add(row,0,"input",deps+["stable/#{row[:key].first}/#{m[1]}"],input,["forward"])
      end
    end
  end

  def codecs(row)
    owner,_,name = row[:key]
    wrapper = owner.delete_suffix("::Type")
    type = wrapper + "::Type"
    used = @models.values.flat_map { _1["attributes"] }.select { "::#{_1["type"]}" == type }
    return if used.empty?
    members = @rows.select { _1[:key].first == type }.to_h { [_1[:key].last,_1[:body]] }
    return unless members[:type] == ":integer" && members[:deserialize] && members[:cast]
    klass = wrapper.delete_prefix("::")
    direct = members[:deserialize] == "value.nil? ? nil : #{klass}.new(Integer(value))" &&
      members[:cast].include?("when #{klass} then value") &&
      members[:cast].include?("when Integer then #{klass}.new(value)")
    indirect = members[:deserialize] == "value.nil? ? nil : id_class[Integer(value)]" &&
      @sources.include?("Class.new(#{klass})") && members[:cast].include?("when #{klass}") &&
      members[:cast].include?("when Integer then id_class[value]") &&
      members[:cast].include?("id_class[Integer(value, 10)]")
    return unless direct || indirect
    deps = ["codec/#{type}","integer storage/#{Digest::SHA256.hexdigest(@schema)}",
      "registered type/#{used.map { _1["name"] }.sort.join(",")}",
      "ordinary integer payload constructed by every caller","wrapper stores payload unchanged",
      "normal public codec domain; invalid inputs outside profile"]
    registration = @registrations[type.delete_prefix("::")]
    classes = [wrapper] # Type.new(self) accepts the base class too.
    deps += registration.last + ["registered subset only: #{registration.first.join(",")}"] if registration
    union = classes.length == 1 ? classes.first : "(" + classes.join(" | ") + ")"
    input = indirect ? "(#{wrapper} | ::Integer | ::String | nil)" : "(#{wrapper} | ::Integer | nil)"
    if owner == type
      case name
      when :cast, :serialize
        add(row,0,"input",deps,input)
        if name == :cast
          add(row,-1,"constructor",deps,wrapper,["nullable"])
        elsif (m = /\Acast\(value\)&\.(\w+)\z/.match(row[:body])) &&
              @rows.any? { _1[:key] == [wrapper,:instance,:initialize] && _1[:body] == "@#{m[1]} = #{m[1]}" }
          add(row,-1,"typeMember",deps+["reader/#{m[1]}"],"::Integer",["nullable"])
        end
      when :deserialize
        add(row,0,"input",deps,"::Integer",["nullable"])
        add(row,-1,"constructor",deps,union,["nullable"])
      when :initialize
        if indirect && row[:body].include?("@id_class = id_class")
          add(row,0,"input",deps,"(" + classes.map { "singleton(#{_1})" }.join(" | ") + ")")
        end
      end
    elsif owner == wrapper
      case name
      when :initialize
        add(row,0,"input",deps,"::Integer") if row[:body].match?(/\A@(\w+) = \1\z/)
      when :[]
        add(row,0,"input",deps,"::Integer") if indirect && row[:body] == "new(value)"
      when :+
        if direct && row[:body].match?(/\A#{klass}\.new\((\w+) \+ other\.\1\)\z/)
          add(row,0,"input",deps+["homogeneous value addition"],wrapper)
        end
      end
    end
  end

  def booleans(row)
    row[:params].each_with_index do |p,i|
      m = /\A(\w+): (?:true|false)\z/.match(p)
      next unless m
      key = m[1]
      text = row[:body]
      # A default alone does not give a complete Ruby input domain.
      next unless text.include?("#{key} ?") || text.lines.last.strip == key
      evidence = ["input profile/boolean keyword used as flag","boolean default/#{key}"]
      add(row,i,"input",evidence,"bool")
      add(row,-1,"predicate",evidence+["return same flag"],"",["forward"]) if text.lines.last.strip == key
    end
  end

  def expression(row)
    text = row[:body]
    if text.match?(/\ARATES\.fetch\(\w+\) \* \(.+ \? \d+ : \d+\) \* \(.+ \? \d+ : \d+\)\z/)
      rates = File.read("#{@root}/#{row[:path]}").lines.grep(/^\s*RATES = /)
      if rates.one? && rates.first.match?(/\{ "[^"]+" => \d+(, "[^"]+" => \d+)* \}\.freeze/)
        add(row,-1,"integerProduct",["frozen integer range","Hash#fetch missing raises","branch arms integers"])
      end
    end
    if text.match?(/\A\w+\.map \{ new\(.+\) \}\.min_by \{ .+ \}\z/)
      add(row,-1,"constructor",["stock new","Enumerable map then min_by","empty input possible",
        "no constructor or subclass override"],row[:key].first,["nullable"])
    end
    if (m = /\Amail\(.+\#\{(\w+)\.id\}/.match(text)) && row[:params].first == m[1]
      domain(row,0,["read/id"],["input profile/record for message subject"])
    end
  end
end
