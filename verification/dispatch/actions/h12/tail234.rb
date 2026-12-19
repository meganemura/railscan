require "json"
require "digest"
require "prism"

# Rebuild from terminal call contracts, never from the narrowed prefix.
root,report=ARGV
require_relative "inputs238"
sources,files,holds,inputs=Inputs238.read(root,report)
held=ENV.fetch("HOLD","").split(",")
edges=Hash.new{|h,k| h[k]=[]}
files.each do |file|
  path=file.fetch("path")
  next unless file["kind"]=="ruby" && path.start_with?("app/")
  src=sources.fetch(path)
  ast=Prism.parse(src)
  abort path unless ast.success?
  ast.value.statements.body.grep(Prism::ClassNode).each do |cls|
    next unless cls.constant_path.is_a?(Prism::ConstantReadNode)
    owner="::#{cls.constant_path.name}"
    cls.body&.body&.grep(Prism::DefNode)&.each do |method|
      next if method.receiver
      key="#{owner}##{method.name}"
      row={path:,line:method.location.start_line,sha:Digest::SHA256.hexdigest(src),key:}
      edges[key]<<row
      next unless method.body.is_a?(Prism::StatementsNode)
      last=method.body.body.last
      next unless last.is_a?(Prism::CallNode) && last.block.nil? && !last.safe_navigation? && !last.attribute_write?
      stack=[method]
      unsafe=false
      until stack.empty?
        n=stack.pop
        unsafe=true if [:return_node,:yield_node,:break_node,:redo_node,:retry_node,:rescue_node,:ensure_node,
          :block_node,:lambda_node,:super_node,:forwarding_super_node].include?(n.type)
        stack.concat(n.compact_child_nodes)
      end
      next if unsafe
      loc=last.location
      sites=file.fetch("calls").select do |c|
        c["method_name"]==last.name.to_s && c["start"].values_at("line","column")==[loc.start_line,loc.start_column] &&
          c["end"].values_at("line","column")==[loc.end_line,loc.end_column]
      end
      next unless sites.one? && sites.first["kind"]=="typed"
      site=sites.first
      next unless site["method_decls"]&.one?
      decl=site["method_decls"].first
      if last.receiver.nil? && decl=="#{owner}##{last.name}" && site["receiver_type"]=="self"
        row[:via]=decl
      elsif last.receiver&.slice=="File" && site["receiver_type"]=="singleton(::File)" && decl=="::IO.write" && last.name==:write
        row[:axiom]="IO.write"
        row[:constant]="File"
        row[:type]="::Integer"
      elsif last.receiver.nil? && last.name==:system && decl=="::Kernel#system" && site["receiver_type"]=="self"
        kwargs=last.arguments&.arguments&.last
        next unless kwargs.is_a?(Prism::KeywordHashNode) && kwargs.elements.one?
        pair=kwargs.elements.first
        next unless pair.is_a?(Prism::AssocNode) && pair.key.slice=="exception:" && pair.value.is_a?(Prism::TrueNode)
        row[:axiom]="Kernel.system.exception"
        row[:precise]="true"
        row[:type]="bool?"
      else
        next
      end
      row[:site]=site.slice("method_decls","start","end","method_name","receiver_type","return_type")
    end
  end
end
proven={}
loop do
  count=proven.size
  edges.each do |key,rows|
    next unless rows.one?
    row=rows.first
    next unless row[:axiom] || proven.key?(row[:via])
    deps=[key,"closed_hosts","stable_lookup","ordinary_control"]+(row[:axiom] ? [row[:axiom],row[:constant]].compact : proven.fetch(row[:via])[:deps])
    next if held.intersect?(deps)
    proven[key]=row.merge(type:row[:type] || proven.fetch(row[:via])[:type],deps:deps.uniq)
  end
  break if count==proven.size
end
eligible=holds.filter_map do |(path,line,owner,name,single),*|
  key="#{owner}##{name}"
  row=proven[key]
  key if !single && row && row.values_at(:path,:line)==[path,line]
end
p eligible
File.write("#{root}/tail234.json",JSON.pretty_generate({eligible:,proven:,inputs:,held:}))
