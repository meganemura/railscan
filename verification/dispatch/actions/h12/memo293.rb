require "prism"
require "json"
require "digest"
require "csv"
require "rbs"
require "parser/ruby34"
module Memo293
  module_function
  def resolve(path,scope)
    return unless path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    parts=path.delete_prefix("::").split("::")
    hosts=path.start_with?("::") ? [Object] : scope
    host=hosts.find{|m|m.const_defined?(parts.first,false)}
    parts.each do |k|
      return unless Module===host && host.const_defined?(k,false) && !host.autoload?(k)
      host=host.const_get(k,false)
    end
    host
  end
  def infer(d,scope,path,writes)
    return :shape if d.receiver || d.parameters || !(Prism::StatementsNode===d.body && d.body.body.one?)
    n=d.body.body.first
    return :shape unless Prism::InstanceVariableOrWriteNode===n
    v=n.value
    return :rhs unless Prism::CallNode===v && v.name==:new && v.receiver && !v.block && !v.safe_navigation?
    return :control if v.breadth_first_search{|x|x.type.to_s.match?(/return|break|block|rescue|ensure|yield|super/)}
    host=scope.first
    return :owner unless host && host.name && (host.instance_methods(false).include?(d.name) || host.private_instance_methods(false).include?(d.name))
    meth=host.instance_method(d.name)
    return :origin unless meth.owner==host && meth.source_location&.first==path && meth.source_location.last==d.location.start_line
    k=resolve(v.receiver.slice,scope)
    return :constant unless Class===k && k.name && resolve("::"+k.name,[])==k
    return :factory unless k.method(:new).owner==Class && !k.method(:new).source_location
    return :writers unless writes[n.name].all?{|w|w.equal?(n) || (Prism::InstanceVariableWriteNode===w && [Prism::NilNode,Prism::FalseNode].include?(w.value.class))}
    {owner:host.name,name:d.name,slot:n.name,lookup:v.receiver.slice,target:k.name,
     visibility:host.private_instance_methods(false).include?(d.name) ? :private : :nonprivate,writes:writes[n.name].map{|w|w.location.start_line},deps:["ordinary_frame","no_hidden_writers","fresh_or_inductive","stable_lexical_scope","core_class_new","no_reload","slot:#{host.name}:#{n.name}","new:#{k.name}"]}
  end
  def scan(n,scope,path,writes,rows)
    case n
    when Prism::ModuleNode,Prism::ClassNode
      host=resolve(n.constant_path.slice,scope)
      scope=!scope.empty? && host && Module===host ? [host]+scope.reject{|m|m==Object} : []
    when Prism::SingletonClassNode
      scope=[]
    when Prism::DefNode
      if n.breadth_first_search{|x|Prism::InstanceVariableOrWriteNode===x}
        result=scope.empty? ? :scope : infer(n,scope,path,writes)
        rows<<{path:,line:n.location.start_line,sha:Digest::SHA256.file(path).hexdigest,result:}
      end
      return
    end
    n.compact_child_nodes.each{|c|scan(c,scope,path,writes,rows)}
  end
end
rows=[]
%w[csv parser rbs].each do |gem|
  root=Gem.loaded_specs.fetch(gem).full_gem_path
  Dir["#{root}/lib/**/*.rb"].sort.each do |path|
    src=File.read(path)
    next unless src.include?("||=")
    tree=Prism.parse(src)
    raise path unless tree.success?
    writes=Hash.new{|h,k|h[k]=[]}
    tree.value.breadth_first_search do |n|
      writes[n.name]<<n if n.type.to_s.match?(/instance_variable_.*(write|target)_node/)
      false
    end
    Memo293.scan(tree.value,[Object],path,writes,rows)
  end
end
File.write(ARGV.fetch(0),JSON.pretty_generate(rows))
p rows.map{|r|Hash===r[:result] ? :conditional : r[:result]}.tally
p rows.filter_map{|r|v=r[:result];[v[:owner],v[:name],v[:target]] if Hash===v}
