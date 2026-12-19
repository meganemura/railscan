# frozen_string_literal: true
require_relative "aligned_exit"

module DurationFlow
  D = "::ActiveSupport::Duration"
  module_function
  def record(fn,remaining,constants)
    return unless fn.body.body.size==2
    set,hash = fn.body.body
    return unless Prism::LocalVariableWriteNode === set && set.value.slice==remaining &&
      Prism::HashNode === hash && !hash.elements.empty?
    fields = hash.elements.map do |entry|
      return unless Prism::AssocNode === entry && Prism::SymbolNode === entry.key
      key = entry.key.unescaped
      return unless /\A\w+\z/.match?(key)
      value = entry.value
      type = if Prism::LocalVariableReadNode === value && value.name==set.name
        D
      elsif Prism::CallNode === value && value.name==:min && !value.arguments && !value.block &&
          Prism::ArrayNode === value.receiver && value.receiver.elements.size==2
        x,y = value.receiver.elements
        return unless x.slice==set.name.to_s && constants.any? { y.slice=="#{_1}.to_f" }
        "(#{D} | ::Float)"
      else
        return
      end
      "#{key}: #{type}"
    end
    "{ "+fields.join(", ")+" }"
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,file,api,out = ARGV
  raise if File.exist?(out)
  digest = Digest::SHA256.file(api).hexdigest
  raise unless digest=="b0eef0b0eecdf138f72eaa45567bf223a3d6972ce047c66306c810aba5d0b30b"
  data = JSON.parse(File.read(ledger))
  path = "app/models/#{file}.rb"
  src = File.read(File.join(app,path))
  sha = Digest::SHA256.hexdigest(src)
  raise unless data["sources"][path]==sha
  tree = Prism.parse(src)
  raise unless tree.success?
  top = tree.value.statements.body.grep(Prism::ClassNode).fetch(0)
  owner = top.constant_path.slice
  defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
  sig = File.read(File.join(root,file+".rbs"))
  constants = top.body.body.grep(Prism::ConstantWriteNode).select { /\A\d+\.seconds\z/.match?(_1.value.slice) }.map { _1.name.to_s }
  writes = []
  top.breadth_first_search do |n|
    writes << n if n.type.to_s.start_with?("instance_variable") && n.type!=:instance_variable_read_node
    false
  end
  d = DurationFlow::D
  changes = {}
  writes.grep(Prism::InstanceVariableWriteNode).each do |w|
    next unless writes.count { _1.name==w.name }==1
    m = /\A(\w+) \+ (\w+)\z/.match(w.value.slice) or next
    next unless constants.include?(m[2]) && sig.lines.any? { _1.include?("def #{m[1]}: ()") && _1.end_with?(" -> ::Float\n") }
    defs.each do |fn|
      next unless Prism::StatementsNode === fn.body && fn.body.body.one?
      tap = fn.body.body.first
      next unless Prism::CallNode === tap && tap.name==:tap && tap.receiver&.slice=="(#{w.name} - #{m[1]})" &&
        Prism::BlockNode === tap.block && !tap.block.body.breadth_first_search { %i[break_node return_node throw_node].include?(_1.type) }
      changes[fn.name.to_s] = [d,w.slice,tap.slice]
      defs.each do |consumer|
        next unless Prism::StatementsNode === consumer.body
        type = DurationFlow.record(consumer,fn.name.to_s,constants) or next
        changes[consumer.name.to_s] = [type,w.slice,tap.slice,consumer.slice]
      end
    end
  end
  raise if changes.empty?
  changes.each do |name,proof|
    key = [owner,"instance",name]
    raise if data["evidence"].any? { _1["key"]==key }
    before = sig.lines.map(&:chomp).grep(/^  (private )?def #{name}: .* -> untyped$/).fetch(0)
    after = before.delete_suffix("untyped")+proof.first
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{path:,sha:,digest:,proof:,constants:,assumes:"Rails seconds, Float + Duration via coerce, Duration - Float, normal tap, standard Array min. Missing ivar raises. No dynamic writes, overrides or alternate entry for clock. Revoke on source or contract changes."}}
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file+".rbs"),sig)
  File.write(File.join(out,"duration_contract.rbs"),"class ActiveSupport::Duration\n  def to_f: () -> ::Float\n  def positive?: () -> bool\nend\n")
  File.write(out+".json",JSON.generate(data))
end
