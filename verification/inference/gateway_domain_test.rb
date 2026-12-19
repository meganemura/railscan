# frozen_string_literal: true
# A direct variadic call must still meet the signature's minimum arity.
require "rbs"
require_relative "gateway_boot"
check = ->(args,count) { GatewayBoot.positional_result(RBS::Parser.parse_method_type("(#{args}) -> ::String"),count) }
raise unless check.call("*untyped",3) == "::String" && check.call("untyped, *untyped",1)
raise if check.call("untyped, *untyped",0) || check.call("?untyped",2)
raise if check.call("*String",2) || check.call("untyped, key: untyped",1)
raise if check.call("untyped, *untyped, untyped",2)
one = {["::One",:save]=>"(*untyped) -> ::String"}
raise unless GatewayBoot.direct(one,:save) == "::One"
raise if GatewayBoot.direct(one.merge(["::Two",:save]=>"(*untyped) -> ::String"),:save)
puts "direct domain checks ok"
