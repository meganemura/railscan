require "json"
require "prism"
require "digest"
require "fileutils"
require "rbs"

# Reviewed archive digests are evidence dependencies, never type discriminants.
ARCHIVES = {
  "wicked"=>"7caf256cb0b8526d9f3af589df78299994c3cfd9aa01c1c9f582bdd9c617931d",
  "devise"=>"d605f2b85854e74e56ee789e2d398702bc2d06e6bcd894717a670a3199c74cc1",
  "prawn"=>"f4e20e3b4f30bf5b9ae37dad15eb421831594553aa930b2391b0fa0a99c43cb6",
  "will_paginate"=>"107b226ebe1d393d274575956a7c472e1eefdd97d8828e01b72d425d15a875b9"
}.freeze

def paths(body,klass,models)
  last=body.last
  last=last.value if Prism::InstanceVariableWriteNode === last
  if Prism::IfNode === last && Prism::ElseNode === last.subsequent
    branches=[last,last.subsequent].map { _1.statements.body.last }
    return unless branches.all? { Prism::CallNode === _1 && !_1.receiver && !_1.block }
    if branches.map(&:name).sort==[:redirect_to,:sign_in_and_redirect] && klass.superclass&.slice&.start_with?("Devise::")
      return ["devise","::Integer","sign_in_and_redirect delegates to redirect_to after authentication; alternate branch redirects too"]
    end
    return
  end
  return unless Prism::CallNode === last && !last.block && !last.safe_navigation?
  case last.name
  when :render_wizard
    return if last.receiver || !klass.body.body.any? { _1.slice == "include Wicked::Wizard" }
    ["wicked","(::Integer | ::String)","skip or finish redirects; render_step renders a template otherwise; save failures do not force success"]
  when :width_of
    return unless body.size==4 && Prism::LocalVariableWriteNode === body.first && body.first.value.slice=="Prawn::Document.new"
    var=body.first.name
    return unless last.receiver&.slice==var.to_s && last.arguments&.arguments&.one?
    font,size=body[1,2]
    return unless Prism::CallNode === font && font.receiver&.slice==var.to_s && font.name==:font &&
      font.arguments.arguments.one? && !font.block && Prism::StringNode === font.arguments.arguments.first &&
      font.arguments.arguments.first.unescaped.match?(/\A(?:Helvetica|Courier)(?:-Bold|-Oblique|-BoldOblique)?\z/)
    return unless Prism::CallNode === size && size.receiver&.slice==var.to_s && size.name==:font_size= &&
      Prism::FloatNode === size.arguments.arguments.first
    ["prawn","::Float","default AFM font registry, metric cache, default spacing; unscaled width * (size / 1000.0)"]
  when :per_page
    page=last.receiver
    return unless Prism::CallNode === page && page.name==:page && !page.block && !page.safe_navigation?
    return unless last.arguments&.arguments&.one?
    count=last.arguments.arguments.first
    return unless Prism::OrNode === count && Prism::IntegerNode === count.right
    # Resolve the relation's model from assignments preceding the final page chain.
    order=page.receiver
    return unless Prism::CallNode === order && order.receiver && !order.block && !order.safe_navigation?
    var=order.receiver
    return unless Prism::LocalVariableReadNode === var || Prism::InstanceVariableReadNode === var
    seed=body[0...-1].find { |n| (Prism::LocalVariableWriteNode === n || Prism::InstanceVariableWriteNode === n) && n.name==var.name }
    return unless seed
    base=seed.value
    base=base.receiver while Prism::CallNode === base
    return unless Prism::ConstantReadNode === base
    model=models.find { _1["name"]==base.slice }
    return unless model && model["class_method_owners"].key?(order.name.to_s)
    ["will_paginate","::ActiveRecord::Relation","#{base.slice} relation through #{order.name}; page extends relation; per_page(value || integer) excludes nil getter"]
  end
end

root,prefix,saved,prior,dest = ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
lock = File.read("#{root}/Gemfile.lock")
sha = Digest::SHA256.hexdigest(lock)
boot = facts.dig("inputs","files","Gemfile.lock")
enabled = sha==boot || ENV["ASSUME_ARCHIVES"]=="1"
changes = JSON.parse(File.read(prefix+".json")).filter_map do |r|
  next unless enabled && r["match"] && r["old"]=="untyped" && r["hosts"]==[r["owner"]]
  file = r["file"]
  path = "#{dest}/#{file}"
  text = File.read(File.exist?(path) ? path : "#{saved}/full/sig/sigfactory/#{file}")
  pattern = /^(  (?:private )?def #{Regexp.escape(r["name"])}: .* -> )untyped$/
  next unless text.scan(pattern).one?
  src = File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  klass = Prism.parse(src).value.breadth_first_search { Prism::ClassNode === _1 && "::"+_1.constant_path.slice==r["owner"] }
  next unless klass
  n = klass.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  next unless n && !n.receiver && Prism::StatementsNode === n.body
  next if n.breadth_first_search { |x| Prism::ReturnNode === x || Prism::EnsureNode === x || Prism::RescueNode === x }
  gem,type,rule=paths(n.body.body,klass,facts["models"])
  next unless gem && gem!=ENV["REVOKE"]
  digest=ARCHIVES.fetch(gem)
  next unless lock.match?(/^  #{Regexp.escape(gem)} \([^)]+\) sha256=#{digest}$/)
  text.sub!(pattern) { "#{$1}#{type}" }
  RBS::Parser.parse_signature(text)
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,text)
  r.slice("owner","name","byte","path","sha","hosts").merge(type:,gem:,digest:,rule:)
end
p changes.map { [_1["name"],_1[:gem],_1[:type]] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,sha:,boot:,enabled:,
  assumptions:["reviewed archives loaded unchanged; ordinary Rails redirect/render; no overridden methods or hidden exits",
    "all reaching pagination bindings preserve seed model; no altered font defaults or plugin wrappers"]}))
