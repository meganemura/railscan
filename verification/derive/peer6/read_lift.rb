require "json"
require "rbs"
loose = ARGV == ["loose"]
rows = JSON.parse(STDIN.readlines.last)
raise unless rows.size == 15
decoded = rows.filter_map do |src,(bounds,(sig,(wrong_sig,wrong_src)))|
  raise if wrong_sig || wrong_src
  if loose && ["record", "(record || (@record = x))"].include?(src.pack("C*").lines[2].split(" = ",2).last.strip)
    raise if sig
    next
  end
  if bounds.empty?
    raise if sig
    next
  end
  decls = RBS::Parser.parse_signature(sig.pack("C*")).last
  raise unless decls.one? && decls.first.name.to_s == "Box" && decls.first.members.one?
  m = decls.first.members.first
  raise unless m.name == :run && m.kind == :instance && m.overloads.one?
  mt = m.overloads.first.method_type
  f = mt.type
  raise if mt.block || f.has_keyword? || f.rest_positionals || f.optional_positionals.any? || f.trailing_positionals.any?
  raise unless f.required_positionals.map { _1.type.to_s } == ["::Coupon"]
  ret = f.return_type
  types = RBS::Types::Union === ret ? ret.types : [ret]
  raise unless types.map(&:to_s) == bounds.uniq
  [src.pack("C*"),sig.pack("C*")]
end
raise unless decoded.size == (loose ? 11 : 13)
if ARGV == ["mixed"]
  raise unless decoded.count { |_,sig| sig.include?("::Voucher") } == 2
  raise unless decoded.any? { |_,sig| sig.include?("(::Coupon | true | ::Voucher)") }
end
puts JSON.pretty_generate(decoded)
