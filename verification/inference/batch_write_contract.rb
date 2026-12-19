# frozen_string_literal: true
require_relative "batch_multi"

module BatchWriteContract
  module_function

  # Compare a write operand with the declared domain. A declaration
  # alone cannot certify dispatch, and an absent key may send nil.
  def domains(rbs,owner)
    decls = RBS::Parser.parse_signature(rbs).last.select do |decl|
      RBS::AST::Declarations::Class === decl && decl.name.to_s == "::#{owner}"
    end
    return {} unless decls.one?
    defs = decls.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind == :instance }
    defs.group_by(&:name).filter_map do |name,group|
      next unless group.one? && group.first.overloads.one? && name.to_s.end_with?("=")
      fn = group.first.overloads.first.method_type.type
      next unless RBS::Types::Function === fn && fn.required_positionals.size == 1
      arg = fn.required_positionals.first.type.to_s
      next unless arg.match?(/\A::(?:Integer|String)\??\z/)
      [name,{domain:arg,line:group.first.location.start_line}]
    end.to_h
  end

  def compare(source,rows,rbs,owner,proof)
    return unless proof[:source] == Digest::SHA256.hexdigest(source)
    matches = BatchMulti.sites(source).select do |site|
      site[:assignment].lefts.map { _1.location.start_offset } == proof[:slots].map { _1[:offset] }
    end
    return unless matches.one?
    site = matches.first
    each = TxNormal.match(site[:loop_call],rows,"::#{owner}::ActiveRecord_Relation#each") or return
    reader = TxNormal.match(site[:key],rows,"::#{owner}##{site[:key].name}") or return
    map = domains(rbs,owner)
    slots = proof[:slots].map do |slot|
      declaration = map[slot[:writer]]
      type = declaration&.dig(:domain)
      relation = if !type || !slot[:operand]
        :unknown
      elsif type == slot[:operand]
        :compatible
      elsif type == slot[:hit] && !type.end_with?("?")
        :missing_key_nil
      else
        :unresolved
      end
      slot.merge(declaration:,relation:)
    end
    {proof:,each:,reader:,slots:,rbs:Digest::SHA256.hexdigest(rbs),verified:false,
     requires:"ordinary projected model records, exact setter dispatch still required"}
  end
end
