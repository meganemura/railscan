# Mechanism controls, independent of the application and of the Lean proofs.
require "json"
counts=Hash.new(0)
JSON.parse(File.read(ARGV.fetch(0))).take(2).each do |row|
  fields=row.fetch("fields").map(&:to_sym)
  klass=Struct.new(*fields)
  args=fields.map{Object.new}
  [:new,:[]].each do |method|
    (0..fields.size).each do |n|
      instance=klass.public_send(method,*args.take(n))
      raise unless instance.to_a==args.take(n)+[nil]*(fields.size-n)
      counts[:positional]+=1
    end
    (0...(1<<fields.size)).each do |mask|
      kw=fields.zip(args).each_with_index.filter_map{|pair,i|pair if mask[i]==1}.to_h
      instance=klass.public_send(method,**kw)
      raise unless instance.to_a==fields.map{|k|kw[k]}
      counts[:keyword]+=1
    end
  end
  obj=klass.new(*args)
  fields.each_with_index do |field,i|
    v=Object.new
    raise unless obj.public_send("#{field}=",v).equal?(v) && obj[i].equal?(v)
    counts[:writer]+=1
  end
  first=fields.first
  raise unless klass.new({first=>1})[0]=={first=>1} && klass.new(**{first=>1})[0]==1
  raise unless klass.new(1,**{fields.last=>2})[1]=={fields.last=>2}
  obj[0]=false
  raise unless obj.public_send(first)==false
  counts[:counterexamples]+=3
end
p [RUBY_VERSION,counts]
