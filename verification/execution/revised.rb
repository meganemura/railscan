require "rbs"
require "digest"
raw = File.read(ARGV.fetch(0))
raise "excerpt changed" unless Digest::SHA256.hexdigest(raw) == "cc443f09f67eec0bfb0226e65a1ec4a56d02b3307967fc9dd5196b97b5175a2b"
by_method = Hash.new { |h,k| h[k] = [] }
owner = method = nil
raw.each_line do |l|
  case l
  when /^# (?:class|interface) (\S+)/
    owner = $1
    method = nil
  when /def ([^:]+): (.+)$/
    method = $1.delete("`")
    by_method[[owner,method]] << $2
  when /^\s+\| (.+)$/
    raise unless method
    by_method[[owner,method]] << $1
  else raise l
  end
end
seen = 0
check = lambda do |name,m,i,t|
  text = by_method.fetch([name,m]).fetch(i)
  actual = RBS::Parser.parse_method_type(text,require_eof:true).type.return_type.to_s
  expected = RBS::Parser.parse_type(t,require_eof:true).to_s
  raise [name,m,i,expected,actual].inspect unless actual == expected
  seen += 1
end
status = '("pending" | "paid" | "shipped")?'
check["::Order::_Record","status",0,status]
rel = "::Order::ActiveRecord_Relation"
raise unless by_method[[rel,"pluck"]][3].include?("(:status column)")
check[rel,"pluck",3,"::Array[#{status}]"]
check[rel,"find",1,"::Array[::Order]"]
%w[::Order ::LineItem].each do |model|
  proxy = "#{model}::ActiveRecord_Associations_CollectionProxy"
  records = "::Array[#{model}]"
  check[proxy,"find",0,model]
  check[proxy,"find",1,model == "::LineItem" ? "::Array[::LineItem?]" : records]
  check[proxy,"find",2,records]
  check[proxy,"replace",0,"#{records}?"]
  check[proxy,"replace",1,"(#{records} | #{proxy})?"]
  %w[delete destroy].each { |m| check[proxy,m,0,"#{records}?"] }
  %w[<< push concat].each { |m| check[proxy,m,0,"self?"] }
end
check["::Customer","orders=",0,"(::Order::ActiveRecord_Associations_CollectionProxy | ::Array[::Order])?"]
check["::Customer","order_ids=",0,"::Array[::Order]?"]
puts "#{seen} selected result arms reparsed"
