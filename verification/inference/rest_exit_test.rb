require_relative "rest_exit"
def read(body)
  t = Prism.parse("def create; #{body}; end")
  raise unless t.success?
  RestExit.adjacent(t.value.statements.body.first,:place)
end
raise unless read("@card = @folder.add(params); place @card").take(3)==%w[@folder add @card]
raise if read("@card = @folder&.add(params); place @card")
raise if read("@card = @folder.add(params); reset; place @card")
raise if read("@card = @folder.add(params); place @other")
raise if read("@card = @folder.add(params); other.place @card")
