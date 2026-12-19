# frozen_string_literal: true
require_relative "poly_exit"
require_relative "partial_receiver"

module FormYieldDomain
  module_function
  def gate(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.name==:form_with && !call.receiver && Prism::BlockArgumentNode === call.block
    args = call.arguments&.arguments
    return unless args&.one? && Prism::KeywordHashNode === args.first
    model,url = %w[model url].map { PolyExit.option(args.first,_1) }
    return unless Prism::LocalVariableReadNode === model && fn.parameters.requireds.one? && fn.parameters.requireds.first.name==model.name
    return unless Prism::CallNode === url && !url.receiver && !url.block && url.arguments&.arguments&.one?
    read = url.arguments.arguments.first
    return unless Prism::CallNode === read && !read.safe_navigation? && !read.block && !read.arguments &&
      Prism::LocalVariableReadNode === read.receiver && read.receiver.name==model.name
    [model.name.to_s,read.name.to_s,read.location.start_offset]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,boot,parent,base,concern,sink,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  raise unless Digest::SHA256.file(boot).hexdigest==d["boot"]
  facts = JSON.parse(File.read(boot))
  files = d.fetch("factory_scan").to_h do |path,h|
    s = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(s)==h
    [path,s]
  end
  rows = d.fetch("evidence")
  post = rows.find { _1["key"].last==sink }.fetch("origin")
  bridge = post.fetch("bridge")
  wrapper = rows.find { _1["key"].last==bridge["wrapper"] && _1.dig("origin","held") }
  child = rows.find { _1["key"]==post.fetch("dependency") }
  raise unless child.dig("origin","row","sites").one?
  path = wrapper["origin"]["path"]
  fn = Prism.parse(files.fetch(path)).value.breadth_first_search { |x| Prism::DefNode === x && x.name.to_s==bridge["wrapper"] }
  param,reader,offset = FormYieldDomain.gate(fn)
  raise unless offset
  owner,mod,callback = [parent,base,concern].map { Prism.parse(files.fetch(_1)).value.statements.body.first }
  _,assoc,types = PolyExit.targets(owner,mod)
  raise unless types && types.uniq==types && owner.constant_path.slice.downcase==reader
  callback_name = callback.constant_path.slice
  raise unless callback.body.slice.include?("instance_variable_set \"@#{'#{instance_name}'}\", @#{reader}.#{assoc}")
  raise unless callback.body.slice.match?(/before_action .*:set_#{assoc}, only: %i\[ [^\]]*edit /)
  held = wrapper["origin"]["held"]
  raise unless held.map { _1["local"] }.sort==types.map(&:downcase).sort
  views = held.map do |h|
    local = h["local"]
    partial = h["partial"]
    raise unless h["ancestors"].include?(callback_name) && h["write"]!="@"+local
    part = partial.delete_prefix("app/views/").sub("/_","/").delete_suffix(".html.erb")
    renderers = files.select { |p,s| p.end_with?(".erb") && s.include?("\"#{part}\"") }
    raise unless renderers.keys.sort==[h["view"],h["view"].sub("/new.","/edit.")].sort
    renderers.each_value { |s| raise unless s.lines.one? { PartialReceiver.render(_1,part,local) } }
    raise unless files.fetch(partial).include?("#{bridge['wrapper']}(#{local},")
    [local,renderers.keys]
  end
  raise unless types.all? { |t| facts["models"].one? { |m| m["name"]==t && m["associations"].any? { _1["name"]==reader && _1["model"]==owner.constant_path.slice } } }
  domain = "("+types.map { "::"+_1 }.join(" | ")+")"
  proof = {views:,parent:,base:,concern:,param:,reader:,offset:,entry:domain+"?",yielded:domain,
    assumes:"Only normal Rails default builder, no model or url override; callback names via conventional inflections; closed valid delegated rows, no extra writers or renderers. Nil input cannot call required reader. Revoke on type list, writes, callback, template or lookup change."}
  consumer = Prism.parse(files.fetch(post.fetch("path"))).value.breadth_first_search { |x| Prism::DefNode === x && x.name.to_s==child["key"].last }
  destination = consumer.parameters.requireds.first.name.to_s
  [[wrapper,param,domain+"?"],[child,destination,domain]].each do |prior,arg,type|
    next if ENV["YIELD_ONLY"] && prior==wrapper
    key = prior["key"]
    file = key.first.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
    sig = File.read(File.join(root,file))
    before = prior["after"]
    raise unless sig.lines.map(&:chomp).include?(before)
    after = before.sub("untyped #{arg}","#{type} #{arg}")
    raise if before==after
    sig = sig.sub(before){ after }
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
    rows.delete(prior)
    rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,"origin"=>{prior:,proof:,bridge:}}
    puts after
  end
  File.write(out+".json",JSON.generate(d))
end
