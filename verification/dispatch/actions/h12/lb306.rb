require "parser/ruby34"
require_relative "inputs238"
require "json"
sources=Inputs238.read(ARGV.fetch(1),"verify230").first
data=JSON.parse(File.read(ARGV.fetch(0)))
klass=Parser::Ruby34
raise unless klass.method(:default_parser).owner==Parser::Base.singleton_class && klass.method(:new).owner==Class
raise unless Digest::SHA256.file(klass.method(:default_parser).source_location.first).hexdigest==data["base"]
raise unless klass.default_parser.instance_variable_get(:@builder).instance_of?(Parser::Builders::Default)
keys=data.fetch("conditional").select{|k,_,_|k=="Ruby34"}.map{|_,m,_|m.to_sym}
seen=[]
completed=0
failed=[]
sources.each do |path,source|
  log=[]
  tp=TracePoint.new(:return) do |e|
    if e.defined_class==klass && keys.include?(e.method_id)
      log<<[e.method_id,e.return_value.class.name]
    end
  end
  begin
    tp.enable{klass.parse(source,path)}
    completed+=1
    seen.concat(log)
  rescue Parser::SyntaxError
    failed<<path
  end
end
p [completed,sources.size,seen.size,seen.map(&:first).uniq.size,keys.size,seen.map(&:last).tally]
File.write(ARGV.fetch(2),JSON.generate({failed:,results:seen.tally.map{|pair,count|[*pair,count]}}))
