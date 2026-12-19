require_relative "src/overloads"
include Sigfactory
def pick(*xs) = xs.empty? ? 1 : "hash"
o = [0,1].map { |n| Overloads::Overload.new(n,0,false,[],[],false,nil,%w[Integer String][n],false) }
c = Overloads::Call.new(0,false,[],true,false)
p [Overloads.agree?(o,c),o.select { Overloads.reachable?(_1,c) }.map(&:returns),[{}, {x:1}].map { |h| pick(**h).class }]
def with_optional(&b) = b ? "block" : 1
o=[nil,"required"].zip(%w[Integer String]).map { |block,t| Overloads::Overload.new(0,0,false,[],[],false,block,t,false) }
c=Overloads::Call.new(0,false,[],false,true)
p [Overloads.agree?(o,c),o.select { Overloads.reachable?(_1,c) }.map(&:returns),[nil,->{}].map { |b| with_optional(&b).class }]
