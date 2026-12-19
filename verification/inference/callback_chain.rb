# frozen_string_literal: true
require_relative "aligned_exit"
module CallbackChain
  module_function
  def chain(write,source,model,c)
    return unless Prism::InstanceVariableWriteNode === write
    n = write.value
    calls = []
    while Prism::CallNode === n
      return if n.safe_navigation? || n.block || n.attribute_write?
      calls.unshift(n)
      n = n.receiver
    end
    return unless Prism::InstanceVariableReadNode === n && n.name==source && !calls.empty?
    type = model
    deps = []
    calls.each_with_index do |call,i|
      key = [type.delete_prefix("::"),"instance",call.name.to_s]
      contract = c[key]
      if !contract && call.name==:limit && type.end_with?("::ActiveRecord_Relation") &&
          call.arguments&.arguments&.one? && Prism::IntegerNode === call.arguments.arguments.first
        contract = {types:[type],axiom:"Relation#limit(Integer) returns relation of same model"}
      end
      return unless contract && contract[:types].uniq.one?
      type = contract[:types].first
      if i.zero?
        return unless type.end_with?("::ActiveRecord_Associations_CollectionProxy") &&
          !Array.public_instance_methods.include?(call.name) && !NilClass.public_instance_methods.include?(call.name)
      end
      return unless /\A::[A-Z]\w*(?:::[A-Z]\w*)*\??\z/.match?(type)
      deps << [key,contract,call.location.start_offset]
    end
    [type,deps]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,concern,callback,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  read = lambda do |p|
    src = File.read(File.join(app,p))
    raise unless data["sources"][p]==Digest::SHA256.hexdigest(src)
    t = Prism.parse(src)
    raise unless t.success?
    t.value.statements.body
  end
  mod = read.call(concern).grep(Prism::ModuleNode).fetch(0)
  owner = mod.constant_path.slice
  raise unless mod.body.body.any? { _1.slice.match?(/\Aincluded do\s+before_action :#{callback}\s+end\z/) }
  fn = mod.body.body.grep(Prism::DefNode).find { _1.name.to_s==callback }
  raise unless fn.body.body.one? && Prism::InstanceVariableWriteNode === fn.body.body.first
  source = fn.body.body.first.name
  prior = data["evidence"].find { _1["key"]==[owner,"instance",callback] } or raise
  model = prior["after"][/::Array\[(::[A-Z]\w*)\]/,1] or raise
  raise unless prior["after"].end_with?("(::Array[#{model}] | #{model})")
  c = AlignedExit.contracts(root)
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/controllers/") && path.end_with?("_controller.rb")
    top = read.call(path).grep(Prism::ClassNode).first
    next unless top && top.body && top.body.body.any? { _1.slice=="include #{owner}" }
    next if top.breadth_first_search { |n| n.respond_to?(:name) && (n.name==:skip_before_action || n.name==source && !n.is_a?(Prism::InstanceVariableReadNode) || Prism::DefNode === n && n.name.to_s==callback) }
    rel = path.delete_prefix("app/controllers/").delete_suffix(".rb")+".rbs"
    original = sig = File.read(File.join(root,rel))
    cls = top.constant_path.slice
    next unless sig.lines[1].split[1]=="::"+cls && sig.lines.include?("  include ::#{owner}\n")
    defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
    defs.each do |action|
      next unless Prism::StatementsNode === action.body && action.body.body.one?
      node = action.body.body.first
      optional = Prism::IfNode === node
      next if optional && (node.subsequent || !node.statements.body.one?)
      write = optional ? node.statements.body.first : node
      answer = CallbackChain.chain(write,source,model,c) or next
      type,deps = answer
      type += "?" if optional && !type.end_with?("?")
      next if action.body.breadth_first_search { %i[return_node yield_node block_node].include?(_1.type) }
      key = [cls,"instance",action.name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      before = sig.lines.map(&:chomp).grep(/^  def #{action.name}: .* -> untyped$/).first or next
      after = before.delete_suffix("untyped")+type
      sig = sig.sub(before) { after }
      puts [cls,after].inspect
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sha:,concern:,callback:,prior:,deps:,optional:,source:,target:write.name,
          assumes:"Standard callback and association dispatch. Array or nil receiver raises on first association, not a global non-null refinement. No alternate writer, override, skip, reflective call or Array/NilClass extension. Withdraw on callback order, class hierarchy, source, API or model changes."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
