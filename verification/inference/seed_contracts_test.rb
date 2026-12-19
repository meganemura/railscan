# frozen_string_literal: true
require_relative "seed_contracts"

def inspect_signatures(*types)
  target = "::Num#+"
  index = {target=>[]}
  types.each do |type|
    source = "class Num\n def +: #{type}\nend"
    SeedContracts.declarations(RBS::Parser.parse_signature(source).last,[target],index,__FILE__)
  end
  SeedContracts.status(index.fetch(target))
end
base = "(Integer) -> Integer"
extra = "(Float) -> Float | ..."
raise unless inspect_signatures(extra) == "unresolved"
raise unless inspect_signatures(base,extra) == "hold"
raise unless inspect_signatures(extra,base) == "hold"
raise unless inspect_signatures(base,"(String) -> Integer | ...") == "single_return_in_inputs"
raise unless inspect_signatures("(Integer) -> Array[untyped]") == "hold"
puts "seed contracts OK"
