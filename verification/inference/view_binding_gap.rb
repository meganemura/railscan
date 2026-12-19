# frozen_string_literal: true
require_relative "controller_fields"
require_relative "partial_receiver"
app,ledger,boot,base,action,out = ARGV
data = JSON.parse(File.read(ledger))
raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
ns = JSON.parse(File.read(boot))["namespaces"].to_h { [_1["name"],_1] }
sources = {}
read = lambda do |p|
  s = File.read(File.join(app,p))
  sources[p] = Digest::SHA256.hexdigest(s)
  raise if data["sources"][p] && data["sources"][p]!=sources[p]
  s
end
basepath = "app/controllers/#{base}.rb"
top = Prism.parse(read.call(basepath)).value.statements.body.first
fn = top.body.body.grep(Prism::DefNode).find { _1.name.to_s==action } or raise
write = fn.body.body.first
raise unless fn.body.body.one? && Prism::InstanceVariableWriteNode === write
entries = []
ns.each do |cls,node|
  next unless node["superclass"]==top.constant_path.slice && !node["defined_methods"].any? { _1["name"]==action }
  name = cls.delete_suffix("Controller").downcase
  view = "app/views/#{name}/#{action}.html.erb"
  next unless File.file?(File.join(app,view))
  src = read.call(view)
  src.each_line.with_index(1) do |line,i|
    part = line[/render "(\w+\/\w+)"/,1] or next
    line.scan(/(\w+): @(\w+)/).each do |local,slot|
      next unless local==slot && PartialReceiver.render(line,part,local)
      partial = "app/views/"+part.sub("/","/_")+".html.erb"
      use = read.call(partial)[/<%=\s*(\w+)\(#{local}[,)]/,1] or next
      next if write.name.to_s=="@"+slot
      entries << {cls:,view:,line:i,partial:,local:,use:,write:write.name,
        ancestors:ControllerFields.ancestors(cls,ns),status:"unresolved: missing action assignment; require callback or external write to exclude nil"}
    end
  end
end
raise if File.exist?(out)
p entries.map { _1.values_at(:cls,:write,:local,:use) }
File.write(out,JSON.generate({boot:data["boot"],sources:,entries:}))
