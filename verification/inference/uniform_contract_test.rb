require_relative "uniform_contract"
site = {positionals:0,keywords:["status"]}
def covered(sig,site)
  UniformContract.covers?(sig+" -> Integer",site)
end
raise unless covered("(*untyped)",site) && covered("(status: untyped)",site)
raise unless covered("(untyped)",site) && covered("(**untyped)",site)
raise if covered("(String)",site) || covered("(status: String)",site)
raise if covered("(other: untyped)",site) || covered("()",site)
raise if covered("(*untyped) { () -> void }",site)
raise if covered("(untyped)",site.merge(positionals:1))
raise unless covered("(untyped, **untyped)",site.merge(positionals:1))
puts "argument coverage OK"
