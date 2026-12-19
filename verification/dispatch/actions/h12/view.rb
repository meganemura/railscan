# Conditional normal exits for implicit receiver calls in a modeled view.
require "prism"
require "json"
require "rbs"
require "digest"
root,probe,out=ARGV
raise if File.identical?(root,out)
host=JSON.parse(File.read(probe))
apis={"content_tag"=>"TagHelper","link_to"=>"UrlHelper","raw"=>"OutputSafetyHelper","image_tag"=>"AssetTagHelper"}
hold=ENV.fetch("HOLD","")
mixed=ENV["MIXED"] && JSON.parse(File.read(ENV.fetch("MIXED")))
rows=[]
host.fetch("files").each do |path,pin|
  source=File.binread(File.join(root,path))
  raise path unless Digest::SHA256.hexdigest(source)==pin
  ast=Prism.parse(source)
  raise unless ast.success?
  mod=ast.value.statements.body.fetch(0)
  owner=mod.constant_path.slice
  file=path.sub("app/helpers","sig/sigfactory").sub(/\.rb$/, ".rbs")
  sig=File.read(File.join(root,file))
  raise unless sig.lines[1].split[1]=="::#{owner}"
  constrained=sig.lines[1].include?(" : ::ActionView::Base, ::#{owner}::_View")
  mod.body.body.grep(Prism::DefNode).each do |m|
    next if m.receiver || !m.body.is_a?(Prism::StatementsNode)
    tail=m.body.body.last
    nullable=tail.is_a?(Prism::IfNode) && !tail.subsequent
    tail=tail.statements&.body&.last if nullable
    next unless tail.is_a?(Prism::CallNode) && !tail.receiver
    name=tail.name.to_s
    next unless apis.key?(name)
    chain=host.fetch("methods").fetch(name)
    deps=["view_entries","stable_lookup","no_hidden_exits","stub_inert",name]
    deps<<"content_tag" if name=="link_to"
    deps<<"standard_builder" if %w[image_tag content_tag link_to].include?(name)
    deps<<"block_capture" if tail.block
    deps<<"tag_forward" if name=="image_tag"
    reason=if m.breadth_first_search{|n|%i[return_node break_node redo_node retry_node yield_node].include?(n.type)}
      "control_transfer"
    elsif chain.dig(0,0)!="ActionView::Helpers::#{apis[name]}"
      "owner"
    elsif name=="link_to" && host["methods"]["content_tag"].dig(0,0)!="ActionView::Helpers::TagHelper"
      "indirect_owner"
    elsif name=="image_tag" && host["methods"]["tag"].map(&:first)!=["ApplicationHelper","ActionView::Helpers::TagHelper"]
      "tag_owner"
    elsif deps.include?(hold)
      hold
    end
    type=nullable ? "::String?" : "::String"
    pattern=/^  def #{Regexp.escape(m.name.to_s)}: .* -> untyped$/
    unless constrained || ENV["VIEW_ONLY"]
      deps.concat(%w[closed_hosts controller_chain missing_raises])
      # Missing sends have no normal exit under stock BasicObject dispatch.
      # Keep the nil arm of a guard even when the send itself cannot return.
      missing=mixed && mixed["pin"]==pin && mixed.fetch("owners").fetch(name).nil? &&
        mixed["owners"]["method_missing"]==["BasicObject",nil]
      reason||="unconstrained_host" unless missing && !deps.include?(hold)
    end
    reason||="signature" unless sig.scan(pattern).one?
    sig.sub!(pattern){|s|s.delete_suffix("untyped")+type} unless reason
    rows<<{owner:,method:m.name,path:,offset:tail.location.start_offset,name:,chain:,deps:,reason:,type:reason ? nil : type}
  end
  if ENV["INTERFACE"] && (constrained || ENV["VIEW_ONLY"])
    contracts={
      "link_to"=>"(?untyped, ?untyped, ?untyped)",
      "image_tag"=>"(untyped, ?untyped)",
      "content_tag"=>"(untyped, ?untyped, ?untyped, ?untyped)",
      "raw"=>"(untyped)"
    }
    active=rows.select{|r|r[:owner]==owner && r[:type]}.map{|r|r[:name]}.uniq
    if active.any?
      interface="::#{owner}::_View"
      unless sig.include?("interface #{interface}\n")
        sig=sig.sub("module ::#{owner}\n","module ::#{owner} : #{interface}\n")
        sig+="\ninterface #{interface}\nend\n"
      end
      prefix,body=sig.split("interface #{interface}\n",2)
      active.each do |name|
        pattern=/^  def #{name}: .* -> untyped$/
        if body.match?(pattern)
          body.sub!(pattern){|s|s.delete_suffix("untyped")+"::String"}
        else
          raise if body.include?("def #{name}:")
          body="  def #{name}: #{contracts.fetch(name)} ?{ (?) -> untyped } -> ::String\n"+body
        end
      end
      sig=prefix+"interface #{interface}\n"+body
    end
  end
  RBS::Parser.parse_signature(sig)
  target=File.join(out,file)
  File.write(target+".new",sig)
  File.rename(target+".new",target)
end
File.write("#{out}/view.json",JSON.pretty_generate({host:,mixed:,rows:,verified:false,interface:!!ENV["INTERFACE"],hold:}))
p rows.map{|r|[r[:method],r[:reason]||r[:type]]}
