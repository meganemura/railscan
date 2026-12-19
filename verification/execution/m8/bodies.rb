require_relative "src/facts"
require_relative "src/contracts"
include Sigfactory
contracts=Contracts.read(File.read("src/contracts.json"))
tests=0
lines=File.readlines("ledger.tsv",chomp:true)
File.open("ledger.tsv","w") do |f|
  f.puts lines.shift+"\tbody_checks"
  lines.each do |line|
    id=line.split("\t").first
    unless id.start_with?("Contract.")
      f.puts line+"\t-"
      next
    end
    c=contracts.fetch(id.split(".")[1].to_i-1)
    items=c.premises.map { |p| Facts::Body.new(p.gem,nil,p.path,p.key,p.bodies.fetch(0),"active",nil) }
    run=->(a){ Contracts.standing([c],a).first.broken }
    raise id unless run.call(items).empty?
    items.each_index do |i|
      [nil,items[i].with(digest:"0"*64),items[i].with(state:"displaced")].each do |bad|
        a=items.dup
        a[i]=bad
        raise id if run.call(a.compact).empty?
        tests+=1
      end
    end
    f.puts line+"\t#{items.size*3}"
  end
end
puts "#{contracts.size} shipped, #{tests} body mutations"
