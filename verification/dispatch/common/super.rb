require "prism"
require "digest"
Rails.application.eager_load!
facts = {}
Dir["app/**/*.rb"].sort.each do |file|
  source = File.read(file)
  Prism.parse(source).value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless klass.body
    def visit(klass,prefix,file,source,facts)
      name = "#{prefix}::#{klass.constant_path.slice}"
      owner = Object.const_get(name)
      klass.body.body.each do |node|
        if node.is_a?(Prism::ClassNode) && node.body
          visit(node,name,file,source,facts)
          next
        end
        next unless node.is_a?(Prism::DefNode) && node.name == :initialize && !node.receiver
        last = node.body&.body&.last
        next unless last && ["super","super()"].include?(last.slice)
        method = owner.instance_method(:initialize)
        path,line = method.source_location
        raise unless File.realpath(path) == File.realpath(file) && line == node.location.start_line && method.owner == owner
        parent = method.super_method
        if parent.owner == Data && last.slice == "super" && parent.source_location.nil?
          reason = "standard Data#initialize returns nil on success"
        elsif parent.owner == ActiveModel::Type::Value && last.slice == "super()"
          loc,num = parent.source_location
          body = Prism.parse_file(loc).value.breadth_first_search { |n| Prism::DefNode === n && n.location.start_line == num }
          tail = body.body.body.last
          next unless tail.is_a?(Prism::InstanceVariableWriteNode) && tail.value.is_a?(Prism::LocalVariableReadNode)
          var = tail.value.name
          next unless body.parameters.keywords.any? { |p| p.name == var && p.value.is_a?(Prism::NilNode) }
          next unless body.body.body.all? { |n| n.is_a?(Prism::InstanceVariableWriteNode) || n.slice == "super()" }
          reason = [Digest::SHA256.hexdigest(body.slice),tail.slice,"omitted keyword uses nil default"]
        else
          next
        end
        facts[name] = {sha:Digest::SHA256.hexdigest(source),line:,call:last.slice,result:"nil",parent:parent.owner.name,reason:}
      end
    end
    visit(klass,"",file,source,facts)
  end
end
File.write("parent.json",JSON.pretty_generate(facts))
