# frozen_string_literal: true
require_relative "aligned_exit"

module RequestGraph
  module_function
  # Least reachable roots, then invalidate every path from an open boundary.
  def unique_self?(ns,owner)
    hosts = ns.select { |n| %w[includes extends prepends].any? { |k| Array(n[k]).include?(owner) } }
    hosts.one? && hosts.first["name"]==owner && Array(hosts.first["extends"]).include?(owner) &&
      %w[includes prepends].none? { |k| Array(hosts.first[k]).include?(owner) }
  end

  def solve(sites)
    live = sites.keys.select { |k| sites[k].any? { _1.last==:request } }
    loop do
      more = sites.keys.select { |k| sites[k].any? { live.include?(_1.last) } } - live
      break if more.empty?
      live.concat(more)
    end
    loop do
      bad = live.reject { |k| sites[k].all? { [:request,:string].include?(_1.last) || live.include?(_1.last) } }
      break if bad.empty?
      live -= bad
    end
    live
  end

  def classify(n,path,parent,audit)
    return :open unless n.arguments&.arguments&.one? && !n.block
    arg = n.arguments.arguments.first
    return :string if audit || Prism::StringNode === arg
    return :raw if path.start_with?("app/controllers/") && /\Arequest\.request_parameters\["\w+"\]\z/.match?(arg.slice)
    return :request if path.start_with?("app/controllers/") && /\Aparams\[:\w+\]\z/.match?(arg.slice)
    return :open unless parent && Prism::LocalVariableReadNode === arg
    id,fn = parent
    return :open unless fn.parameters&.requireds&.one? && arg.name==fn.parameters.requireds.first.name
    return :open if fn.breadth_first_search { |x| x.respond_to?(:name) && x.name==arg.name && x.type.to_s.start_with?("local_variable") && !x.type.to_s.include?("read") || Prism::BlockNode === x }
    id
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,out,aligned,audit,*specs = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  targets = specs.to_h { |s| owner,name,file,path = s.split(","); [name,[owner,file,path]] }
  raise unless targets.size==specs.size
  sites = targets.transform_values { [] }
  sources = {}
  pairs = JSON.parse(File.read(aligned)).to_h { |r| [r["path"],r] }
  excluded = []
  Dir.glob("{app,lib,config,db,test}/**/*.rb",base:app).sort.each do |path|
    src = File.read(File.join(app,path))
    next unless targets.keys.any? { src.include?(_1) }
    sha = sources[path] = Digest::SHA256.hexdigest(src)
    raise if data["sources"][path] && data["sources"][path]!=sha
    t = Prism.parse(src)
    raise path unless t.success?
    index = pairs.dig(path,"sha")==sha ? AlignedExit.index(pairs[path]["pairs"]) : {}
    visit = lambda do |n,parent|
      k = n.name.to_s if n.respond_to?(:name)
      if Prism::DefNode === n
        parent = targets.dig(k,2)==path ? [k,n] : nil
      elsif Prism::CallNode === n && targets.key?(k)
        from = n.receiver&.slice==targets[k].first ? RequestGraph.classify(n,path,parent,path.start_with?("test/") && sha==audit) : :open
        other = AlignedExit.lookup(n,index)
        if !n.receiver && other && other.first.end_with?("."+k) && other.first!="::#{targets[k].first}.#{k}" && !other.first.include?("::ClassMethods")
          excluded << [path,n.location.start_offset,other]
        else
          sites[k] << [path,n.location.start_offset,n.slice,from]
        end
      elsif Prism::SymbolNode === n && targets.key?(n.unescaped)
        sites[n.unescaped] << [path,n.location.start_offset,n.slice,:open]
      end
      n.compact_child_nodes.each { visit.call(_1,parent) }
    end
    visit.call(t.value,nil)
  end
  p sites.values.flatten(1).select { _1.last==:open }
  p sites.transform_values { _1.map(&:last).tally }
  alias_src = File.read(File.join(root,"request_value.rbs"))
  raw = sites.values.flatten(1).any? { _1.last==:raw }
  if raw
    raise "mixed input domains" if sites.values.flatten(1).any? { _1.last==:request }
    alias_src = "type raw_request_value = ::String | ::Integer | ::Float | bool | nil | ::ActionDispatch::Http::UploadedFile | ::Hash[::String, ::raw_request_value] | ::Array[::raw_request_value]\n"
  end
  roots = sites.transform_values { |edges| edges.map { |edge| edge.last==:raw ? [:request] : edge } }
  RequestGraph.solve(roots).each do |name|
    owner,file,path = targets.fetch(name)
    file += ".rbs"
    sig = File.read(File.join(root,file))
    o = sig.lines[1].split[1].delete_prefix("::")
    concern = o.end_with?("::ClassMethods")
    instance = concern || (sig.lines[1].start_with?("module ") && sig.lines.include?("  extend ::#{o}\n") && File.read(File.join(app,path)).lines.any? { _1.strip=="extend self" })
    if instance && !concern
      facts = File.read(ENV.fetch("FACTS"))
      raise unless Digest::SHA256.hexdigest(facts)==data["boot"]
      raise unless RequestGraph.unique_self?(JSON.parse(facts).fetch("namespaces"),o)
    end
    key = [o,instance ? "instance" : "singleton",name]
    if concern
      raise unless data["evidence"].any? { _1["key"]==key && _1.dig("origin","host")==owner }
    else
      raise unless o==owner
    end
    lines = sig.lines.map(&:chomp).grep(/^  def #{instance ? "" : "self\\."}#{Regexp.escape(name)}: \(untyped \w+\)/)
    raise unless lines.one?
    before = lines.first
    after = before.sub("(untyped ",raw ? "(::raw_request_value " : "(::request_value ")
    puts after
    sig = sig.sub(before) { after }
    RBS::Parser.parse_signature(sig)
    target = File.join(out,file)
    raise if File.exist?(target)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,sig)
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.size <= 1
    if prior.one?
      raise unless prior.first["boot"]==data["boot"] && before.end_with?(prior.first.fetch("after"))
      data["evidence"].delete(prior.first)
    end
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,sites:,excluded:,sources:,alias:alias_src,audit:,specs:,
        assumes:"standard request parser and controller params; audited test calls pass Strings. Single dispatch, no other external, reflective or template entry. Withdraw on source set, caller, request domain, alias or dispatch change."}}
  end
  File.write(File.join(out,"raw_request_value.rbs"),alias_src) if raw && File.directory?(out)
  File.write(out+".json",JSON.generate(data))
end
