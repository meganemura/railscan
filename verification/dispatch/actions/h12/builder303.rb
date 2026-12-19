require "prism"
require "json"
require "digest"
require "rbs"
require "parser/ruby34"
module Builder303
  module_function
  def exits(n)
    case n
    when Prism::StatementsNode then exits(n.body.last)
    when Prism::IfNode then exits(n.statements)+exits(n.subsequent)
    when Prism::ElseNode then exits(n.statements)
    when Prism::ReturnNode then n.arguments&.arguments&.one? ? exits(n.arguments.arguments.first) : [nil]
    else [n]
    end
  end
  def all(d)
    return [] unless Prism::StatementsNode===d.body
    values=exits(d.body)
    d.breadth_first_search do |n|
      values+=exits(n) if Prism::ReturnNode===n
      false
    end
    values
  end
end
b=Parser::Builders::Default
path=b.instance_method(:n).source_location.first
tree=Prism.parse_file(path)
raise unless tree.success?
defs={}
tree.value.breadth_first_search do |d|
  if Prism::DefNode===d && !d.receiver && (b.method_defined?(d.name,true) || b.private_method_defined?(d.name))
    m=b.instance_method(d.name)
    defs[d.name]=d if m.owner==b && m.source_location==[path,d.location.start_line]
  end
  false
end
raise unless defs.fetch(:n).body.slice=="AST::Node.new(type, children, :location => source_map)"
raise unless b.new.send(:n,:nil,[],nil).instance_of?(Parser::AST::Node) && Parser::AST::Node.method(:new).owner==Class
known={n:[:n]}
loop do
  count=known.size
  defs.each do |name,d|
    next if known.key?(name)
    xs=Builder303.all(d)
    next if xs.empty? || !xs.all?{|x|Prism::CallNode===x && x.receiver.nil? && !x.block && known.key?(x.name)}
    known[name]=[name]+xs.flat_map{|x|known.fetch(x.name)}.uniq
  end
  break if known.size==count
end
held=ENV.fetch("HOLD","").split(",")
results=JSON.parse(File.read(ARGV.fetch(0))).map do |report|
  name=report.fetch("name")
  require "parser/#{name.downcase}"
  k=Parser.const_get(name)
  raise unless k.instance_method(:initialize).owner==Parser::Base
  file=k.instance_method(report.fetch("rows").first.fetch("key").last).source_location.first
  sha=Digest::SHA256.file(file).hexdigest
  rows=report["rows"].to_h{|r|[r.fetch("key"),r]}
  found=[]
  Prism.parse_file(file).value.breadth_first_search do |d|
    if Prism::DefNode===d && !d.receiver && (r=rows[[d.location.start_line,d.name.to_s]])
      raise unless sha==r["sha"]
      next false unless Prism::StatementsNode===d.body && d.body.body.size==2
      w,read=d.body.body
      next false unless Prism::LocalVariableWriteNode===w && Prism::LocalVariableReadNode===read && read.name==w.name
      v=w.value
      next false unless Prism::CallNode===v && v.receiver&.slice=="@builder" && !v.safe_navigation? && !v.block && known.key?(v.name)
      next false if v.breadth_first_search{|n|Prism::ReturnNode===n || Prism::BlockNode===n}
      m=k.instance_method(d.name)
      next false unless m.owner==k && m.source_location==[file,d.location.start_line]
      deps=%w[exact_default_builder no_frame_escape stable_lookup lexical_ast core_new]+known.fetch(v.name).map(&:to_s)
      found<<{key:r["key"],site:v.location.start_offset,deps:,active:!held.intersect?(deps)}
    end
    false
  end
  {name:,sha:,total:rows.size,found:}
end
cert={builder:Digest::SHA256.file(path).hexdigest,methods:known,results:}
File.write(ARGV.fetch(1),JSON.generate(cert))
active=results.sum{|r|r[:found].count{|f|f[:active]}}
p [known.size,results.sum{|r|r[:total]},active]
