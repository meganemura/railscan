require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
proof=JSON.parse(File.read(out+".json"))
raise unless proof["edges"].map(&:last).tally=={"start"=>1,"connections"=>17,"public_addresses"=>1,"download_from"=>1,"resolve_public_ips"=>1}
%w[gem each options writes].each do |mode|
  root=out+"-"+mode
  proof["rules"].each do |file,name,old,new_type,deps|
    row=File.readlines(root+"/"+file+".rbs").find{|l|l.include?("def #{name}:")}
    raise unless row.include?(mode=="gem" || deps.include?(mode) || deps.intersect?(proof["held"]) ? old : new_type)
  end
end
# A later keyword expansion may replace earlier entries.
options={host:nil}
record={host:"example",**options}
raise unless record[:host].nil?
rows=[record]
other=rows
rows.clear
other << false
raise unless rows==[false]
# The end of each is unreachable only with both nonempty and stable inputs.
def exit_shape(items)
  raise ArgumentError if items.empty?
  items.each do |item|
    return :value if item
    raise ArgumentError if item==items.last
  end
end
raise unless exit_shape([true])==:value
begin
  exit_shape([false])
  raise
rescue ArgumentError
end
