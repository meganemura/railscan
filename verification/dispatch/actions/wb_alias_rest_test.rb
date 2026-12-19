require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
rules=JSON.parse(File.read(out+".json"))["rules"]
%w[primary alias render flags].each do |dep|
  rules.each do |file,name,old,new_type,deps|
    row=File.readlines("#{out}-#{dep}/#{file}.rbs").find{|l|l.include?("def #{name}:")}
    raise unless row.include?(deps.include?(dep) ? old : new_type)
  end
end
sample=Class.new do
  def emit = "text"
  alias_method :snapshot, :emit
  def emit = 1
end.new
raise unless sample.emit==1 && sample.snapshot=="text"
opts={enabled:true}
shared=opts
shared[:enabled]=1
raise if [true,false].include?(opts[:enabled])
