# frozen_string_literal: true
require_relative "callback_chain"

module ControllerFields
  module_function
  def ancestors(owner,ns)
    queue = [owner]
    seen = []
    until queue.empty?
      name = queue.shift
      next if seen.include?(name) || name=="ActionController::Base"
      node = ns[name] or return
      seen << name
      queue.concat(Array(node["includes"])+Array(node["prepends"])+Array(node["superclass"]))
    end
    seen
  end

  def writes(root,field)
    out = []
    rejected = root.breadth_first_search do |n|
      if Prism::CallNode === n
        next true if %i[instance_variable_set remove_instance_variable class_eval module_eval eval].include?(n.name)
        next true if %i[attr_accessor attr_writer].include?(n.name) && n.arguments&.arguments&.any? { _1.slice==":"+field.delete_prefix("@") }
      end
      next false unless n.respond_to?(:name) && n.name.to_s==field
      next false if Prism::InstanceVariableReadNode === n
      next true unless Prism::InstanceVariableWriteNode === n
      out << n
      false
    end
    out unless rejected
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  ns = JSON.parse(File.read(boot))["namespaces"].to_h { [_1["name"],_1] }
  scopes = Hash.new { |h,k| h[k]=[] }
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise unless Digest::SHA256.hexdigest(src)==sha
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.each do |n|
      next unless Prism::ClassNode === n || Prism::ModuleNode === n
      scopes[n.constant_path.slice] << [path,n]
    end
  end
  c = AlignedExit.contracts(root)
  data["evidence"].each do |e|
    o = e["origin"]
    next unless o && o["callback"] && o["source"] && o["target"] && o["prior"].is_a?(Hash)
    owner = e["key"].first
    field = o["target"]
    names = ControllerFields.ancestors(owner,ns) or next
    next unless names.all? { scopes[_1].one? }
    model = o["prior"]["after"][/::Array\[(::[A-Z]\w*)\]/,1] or next
    writes = []
    sources = {}
    ok = names.all? do |name|
      path,scope = scopes[name].first
      sources[path] = data["sources"][path]
      found = ControllerFields.writes(scope,field)
      next false unless found
      found.all? do |w|
        answer = CallbackChain.chain(w,o["source"].to_sym,model,c)
        next false unless answer && name==owner
        writes << [path,w.location.start_offset,*answer]
        true
      end
    end
    next unless ok && !writes.empty?
    types = writes.map { _1[2].delete_suffix("?") }.uniq
    next unless types.one?
    t = types.first+"?"
    file = o["path"].delete_prefix("app/controllers/").delete_suffix(".rb")+".rbs"
    sig = File.read(File.join(root,file))
    next if sig.lines.any? { _1.strip.start_with?(field+":") }
    sig = sig.lines.insert(2,"  #{field}: #{t}\n").join
    RBS::Parser.parse_signature(sig)
    target = File.join(out,file)
    raise if File.exist?(target)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target,sig)
    (data["controller_fields"] ||= []) << {owner:,field:,type:t,names:,sources:,writes:,key:e["key"],
      assumes:"Source-complete application controller graph, no external writer or dynamic method, same callback preconditions. Unset state included. Revoke on ancestor, scope, source set or alias change."}
    p [owner,field,t,writes.size,names.size]
  end
  File.write(out+".json",JSON.generate(data))
end
