# Finite inclusion check. The concrete shapes enumerate Ruby's two
# keyword-to-positional and block-pass alternatives for a non-keyword callee.
require "sigfactory/overloads"
o=Sigfactory::Overloads
n=0
(0..3).to_a.product([0,1,2],[false,true],[nil,"optional","required"]).each do |req,opt,rest,block|
  overload=o::Overload.new(required:req,optional:opt,rest:,required_keywords:[],optional_keywords:[],
    rest_keywords:false,block:,returns:"R",any:false)
  (0..2).to_a.product([false,true],[false,true],[false,true],[false,true]).each do |base,splat,known,kw,passed|
    call=o::Call.new(positionals:base,splat:,keywords:known ? ["x"] : [],keyword_splat:kw,block:passed ? nil : false)
    shapes=(splat ? (0..5).to_a : [0]).product(kw ? [false,true] : [false],passed ? [true,false] : [false])
    concrete=shapes.any? do |extra,present,actual|
      count=base+extra+((known || present) ? 1 : 0)
      count>=req && (rest || count<=req+opt) && (actual ? !block.nil? : block!="required")
    end
    raise [overload,call,concrete].inspect unless o.reachable?(overload,call)==concrete
    n+=1
  end
end
p n
