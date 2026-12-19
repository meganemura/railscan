require_relative "json_array_exit"

def matches?(parse, fallback = "[obj]", rescue_value = "nil")
  tree = Prism.parse(<<~SRC)
    def unpack(input)
      if input
        obj = #{parse}
        obj.is_a?(Array) ? obj : #{fallback}
      end
    rescue JSON::ParserError
      #{rescue_value}
    end
  SRC
  raise unless tree.success?
  JsonArrayExit.match(tree.value.statements.body.first)
end
raise unless matches?("JSON.parse(input)")
raise if matches?("JSON.parse(input, symbolize_names: true)")
raise if matches?("JSON.parse(input)", "obj")
raise if matches?("JSON.parse(input)", "[obj]", "false")
raise if matches?("JSON.parse(input)", "[obj]", "return 42 if input; nil")
raise unless JSON.parse('{"a":1}',symbolize_names:true).keys == [:a]
puts "JSON exit checks OK"
