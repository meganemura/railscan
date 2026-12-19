# frozen_string_literal: true
require_relative "literal_effect"
require "rbs"
require "json"

ARGV.each do |path|
  a,b,c = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  rows = b["mid"]["calls"].map { _1.transform_keys(&:to_sym) }
  source = a.fetch("source")
  cases = {
    source=>{"::String"=>"::String","nil"=>"false"},
    source.sub("if value\n","unless value\n")=>{"::String"=>"false","nil"=>"nil"},
    source.sub('read_conditional("ok")','read_conditional(0)')=>{"::Integer"=>"::Integer","nil"=>"false"}
  }
  cases.each do |text,expected|
    proof = WriteRecovery.derive(text,"Coupon",rows,a["boot"],join:true)
    calls = LiteralEffect.derive(text,"Coupon",rows,a["boot"])
    input = c["candidate"].dup
    LiteralEffect.specialize(input,proof,calls)
    raise unless proof[:read_conditional][:split] == expected
    RBS::Parser.parse_signature(input)
    raise unless input.include?("[Result] (Result raw) ?{ (?) -> untyped } -> (Result | false)")
    old = input.dup
    LiteralEffect.specialize(input,proof,calls)
    raise unless input == old
    absent = WriteRecovery.derive(text,"Coupon",rows,"other_boot",join:true)
    raise unless LiteralEffect.specialize(c["candidate"].dup,absent,calls) == c["candidate"]
  end
end
