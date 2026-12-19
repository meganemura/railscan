require "prism"
require "json"
require "digest"
root,ledger=ARGV
proof=JSON.parse(File.read(ledger))
raise unless proof.fetch("hold").empty? && proof.fetch("boot").start_with?("b54a88c7de84149b")
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
sites=proof.fetch("sites")
edges=[]
sites.group_by(&:first).each do |path,rows|
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  stack=[[tree.value,[]]]
  until stack.empty?
    n,parents=stack.pop
    n.compact_child_nodes.each { |child| stack<<[child,parents+[n]] }
    next unless Prism::CallNode===n && n.name==:bearer_headers
    arg=n.arguments&.arguments&.first
    next unless Prism::LocalVariableReadNode===arg && arg.name==:token
    target=parents.reverse.find do |p|
      Prism::BlockNode===p && p.parameters&.parameters&.requireds&.any? { |r| Prism::RequiredParameterNode===r && r.name==:token }
    end
    if target
      owner=parents.fetch(parents.index(target)-1)
      raise unless owner.name==:each
      source=owner.receiver
      pos=target.parameters.parameters.requireds.index { |r| Prism::RequiredParameterNode===r && r.name==:token }
      if Prism::CallNode===source && source.name==:product
        raise if source.block
        source=[source.receiver,*source.arguments.arguments].fetch(pos)
        raise unless source.name==:read_only_tokens
        arm="product#{pos}"
      else
        raise unless pos.zero?
        if Prism::ArrayNode===source
          raise unless source.elements.all? { |e| Prism::ConstantReadNode===e }
          arm=:array
        else
          raise [path,n.location.start_line,source.name].inspect unless source.name==:read_only_tokens
          arm=:list
      end
      end
    elsif parents.any? { |p| Prism::DefNode===p && p.name==:api_headers }
      arm=:forward
    else
      block=parents.reverse.find { |p| Prism::BlockNode===p && p.body.is_a?(Prism::StatementsNode) && p.body.body.first.is_a?(Prism::LocalVariableWriteNode) && p.body.body.first.name==:token }
      raise unless block && block.body.body.first.value.name==:admin_token
      raise unless block.body.body.first.location.end_line<n.location.start_line
      arm=:issued
    end
    edges<<[path,n.location.start_line,arm]
  end
end
raise unless edges.size==sites.count { |row|row.last=="token" }
controller="app/controllers/oauth/tokens_controller.rb"
lines=File.readlines(root+"/"+controller)
responses=lines.each_index.select { |i| lines[i].match?(/access_token: access_token\.raw_token,/) }.map(&:succ)
raise unless responses==[89,105]
puts JSON.pretty_generate(ledger:Digest::SHA256.file(ledger).hexdigest,edges:edges,response:[controller,responses],counts:edges.map(&:last).tally)
