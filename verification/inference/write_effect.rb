# frozen_string_literal: true
require_relative "heap_frame"
require "prism"
require "digest"

module WriteEffect
  module_function

  def nodes(root)
    all = [root]
    all.each { all.concat(_1.compact_child_nodes) }
    all
  end

  # A method's normal result need not be the argument it stores.
  def summary(source,name,owner:nil)
    parsed = Prism.parse(source)
    return unless parsed.success?
    classes = parsed.value.statements.body.grep(Prism::ClassNode).select { !owner || _1.constant_path.slice == owner }
    return if classes.empty? || (!owner && classes.size != 1)
    cls = classes.first
    return unless Prism::ClassNode === cls && cls.body
    defs = classes.flat_map { _1.body&.body.to_a }.grep(Prism::DefNode).reject(&:receiver).select { _1.name == name }
    return unless defs.one?
    fn = defs.first
    return unless fn.parameters&.requireds&.one? && fn.parameters.requireds == fn.parameters.compact_child_nodes &&
      Prism::StatementsNode === fn.body
    parameter = fn.parameters.requireds.first.name
    return unless parameter
    effects = {}
    calls = []
    fn.body.body.each do |write|
      return unless Prism::InstanceVariableWriteNode === write
      value = write.value
      case value
      when Prism::LocalVariableReadNode
        return unless value.name == parameter && value.depth.zero?
        fact = {argument:0}
      when Prism::IntegerNode
        fact = {type:"::Integer",literal:value.value}
      when Prism::CallNode
        while value
          return unless Prism::CallNode === value && !value.block && !value.arguments && !value.safe_navigation?
          calls << [value.name,value.message_loc.start_offset]
          value = value.receiver
        end
        fact = {open:true}
      else return
      end
      effects[write.name] = fact.merge(at:write.location.start_offset)
    end
    {owner:cls.constant_path.slice,name:,source:Digest::SHA256.hexdigest(source),effects:,calls:,
     requires:"exact method body, normal completion, no alias writes, reentry, overrides or concurrent mutation"}
  end

  def sites(source,proof,external:false)
    return [] unless proof
    sha = Digest::SHA256.hexdigest(source)
    return [] unless external || sha == proof[:source]
    parsed = Prism.parse(source)
    return [] unless parsed.success?
    nodes(parsed.value).grep(Prism::DefNode).reject(&:receiver).flat_map do |fn|
      next [] unless Prism::StatementsNode === fn.body
      region = nodes(fn.body)
      next [] if region.any? { Prism::DefNode === _1 || Prism::ClassNode === _1 || Prism::ModuleNode === _1 }
      region.grep(Prism::CallNode).filter_map do |call|
        next unless call.name == proof[:name] && !call.block && !call.safe_navigation? && call.arguments&.arguments&.one?
        if external
          slot = call.receiver
          next unless Prism::InstanceVariableReadNode === slot
          changes = region.select { _1.type.to_s.start_with?("instance_variable_") && _1.respond_to?(:name) && _1.name == slot.name && !(Prism::InstanceVariableReadNode === _1) }
          next unless changes.one? && Prism::InstanceVariableWriteNode === changes.first &&
            fn.body.body.include?(changes.first) && changes.first.location.end_offset < slot.location.start_offset
          ctor = changes.first.value
          next unless Prism::CallNode === ctor && ctor.name == :new && !ctor.block && !ctor.safe_navigation? &&
            Prism::ConstantReadNode === ctor.receiver && ctor.receiver.slice == proof[:owner]
        else
          next if call.receiver
        end
        arg = call.arguments.arguments.first
        type = {Prism::StringNode=>"::String",Prism::IntegerNode=>"::Integer",Prism::NilNode=>"nil"}[arg.class]
        facts = proof[:effects].filter_map do |key,e|
          next if e[:open]
          result = e[:argument] == 0 ? type : e[:type]
          [key,result] if result
        end.to_h
        {caller:fn.name,line:call.message_loc.start_line,offset:call.message_loc.start_offset,source:sha,
         post:facts,receiver:call.receiver&.slice || "self",conditional:true,
         requires:"receiver stable, exact lexical self and dispatch, control reaches normal continuation"}
      end
    end
  end
end

module WriteEffect
  # Attach the terminal value only if the independently derived exit
  # belongs to this exact writer, method and source revision.
  def self.with_exit(proof,exit)
    return unless proof && exit && proof[:source] == exit.dig(:spine,:source)
    method,field,offset,types = exit[:helper]
    current = proof[:effects][field]
    return unless proof[:name] == method && current && current[:open] && current[:at] == offset &&
      proof[:effects].values.map { _1[:at] }.max == offset && types.any?
    proof.merge(effects:proof[:effects].merge(field=>{at:offset,type:types.join(" | ")}),
      exit:,normal:types)
  end
end

module WriteEffect
  # Validate the sends after the projected write. An instance send
  # can reenter a writer even when its return type is unchanged.
  def self.frame(proof,methods,rows,value)
    later = proof[:calls].select { _1.last > value[:at] }
    return [] if later.empty?
    return unless later.size == 2 && later.first.first == :none
    owner = proof[:owner]
    selector = later.last.first
    defs = methods.select { _1.name == selector }
    return unless defs.one? && !defs.first.parameters
    body = defs.first.body
    return unless Prism::StatementsNode === body && body.body.one?
    choice = body.body.first
    return unless Prism::IfNode === choice && Prism::ElseNode === choice.subsequent
    targets = [choice.statements,choice.subsequent.statements].map do |arm|
      return unless arm&.body&.one? && Prism::ConstantReadNode === arm.body.first
      "::#{arm.body.first.name}.none"
    end
    edges = []
    nodes(choice.predicate).each do |n|
      case n
      when Prism::CallNode
        return if n.block || n.safe_navigation?
        if n.receiver
          return unless n.name == :== && n.arguments&.arguments&.one?
          edge = TxNormal.match(n,rows,"::Integer#==") or return
        else
          return if n.arguments || methods.any? { _1.name == n.name }
          edge = TxNormal.match(n,rows,"::#{owner}##{n.name}") or return
        end
        edges << edge
      when Prism::ArgumentsNode,Prism::IntegerNode
      else return
      end
    end
    writer = methods.find { _1.name == proof[:name] }
    tail = writer.body.body.last.value
    return unless Prism::CallNode === tail && tail.name == :none && Prism::CallNode === tail.receiver &&
      tail.receiver.name == selector && !tail.receiver.receiver
    edge = TxNormal.match(tail.receiver,rows,"::#{owner}##{selector}") or return
    hits = rows.select { _1[:line] == tail.message_loc.start_line && _1[:name].to_s == "none" }
    return unless hits.one? && hits.first[:kind].to_s == "typed" && hits.first[:reached].sort == targets.uniq.sort
    edges+[edge,{offset:tail.message_loc.start_offset,targets:targets.uniq.sort,
      requires:"generated predicate readers and model none preserve receiver state"}]
  end

  def self.project(source,owner,rows,boot)
    parsed = Prism.parse(source)
    return {} unless parsed.success? && boot
    body = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }.flat_map { _1.body&.body.to_a }
    attrs = body.grep(Prism::CallNode).select { _1.name == :attr_reader && !_1.receiver && !_1.block }
      .flat_map { _1.arguments&.arguments.to_a }.grep(Prism::SymbolNode).map(&:unescaped)
    methods = body.grep(Prism::DefNode).reject(&:receiver)
    methods.each_with_object({}) do |fn,out|
      next unless Prism::StatementsNode === fn.body && fn.body.body.size == 2 && methods.one? { _1.name == fn.name }
      write,read = fn.body.body
      next unless [write,read].all? { Prism::CallNode === _1 && !_1.receiver && !_1.block } &&
        !read.arguments && write.arguments&.arguments&.one?
      next unless attrs.count(read.name.to_s) == 1 && methods.none? { _1.name == read.name }
      next if fn.parameters && fn.parameters.compact_child_nodes != fn.parameters.requireds
      proof = summary(source,write.name,owner:) or next
      value = proof[:effects][:"@#{read.name}"]
      next if !value || value[:open]
      guards = frame(proof,methods,rows,value) or next
      edges = [write,read].map { TxNormal.match(_1,rows,"::#{owner}##{_1.name}") }
      next if edges.include?(nil)
      arg = write.arguments.arguments.first
      input = Prism::LocalVariableReadNode === arg && arg.depth.zero? &&
        fn.parameters&.requireds&.one? && fn.parameters.requireds.first.name == arg.name
      literal = {Prism::IntegerNode=>"::Integer",Prism::StringNode=>"::String"}[arg.class]
      next unless input || literal
      parameter = value[:argument] == 0 && input ? arg.name : nil
      type = value[:type] || literal || "Result"
      out[fn.name] = {heap:(HeapFrame.obligation(guards) if parameter),normal:[type],parameter:,boot:,source:proof[:source],deps:edges+guards+[proof],
        requires:"direct attr_reader, no generated override, same receiver and normal completion",status: :conditional}
    end
  end
end
