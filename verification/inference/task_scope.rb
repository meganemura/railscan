# frozen_string_literal: true
require File.expand_path("verification/derive/inventory")
require "fileutils"
require_relative "relation_origin"

# Conditional normal exit of a zero-argument model scope. The first join
# establishes the model. Subsequent filtering and distinct keep its rows.
module TaskScope
  module_function
  def steps(node)
    chain = []
    while Prism::CallNode === node && !node.safe_navigation? && !node.block
      args = node.arguments&.arguments || []
      case node.name
      when :distinct
        return unless args.empty?
      when :where
        return unless args.size == 1 && Prism::StringNode === args.first
      when :left_outer_joins,:joins
        return unless args.size == 1 && (Prism::StringNode === args.first || Prism::SymbolNode === args.first)
      else
        return
      end
      chain << [node.name,args.first]
      node = node.receiver
    end
    return if node || !%i[joins left_outer_joins].include?(chain.last&.first)
    chain.reverse
  end

  def derive(row,model,index)
    owner,kind,name = row[:key]
    return unless kind == :singleton && row[:node].receiver.is_a?(Prism::SelfNode) &&
      row[:params].empty? && row[:types] == ["untyped"] && model && owner == "::#{model['name']}"
    body = row[:node].body
    return unless Prism::StatementsNode === body && body.body.size == 1
    chain = steps(body.body.first)
    return unless chain
    relation = "#{owner}::ActiveRecord_Relation"
    proof = chain.map.with_index do |(method,arg),i|
      return if i > 0 && !%i[where distinct].include?(method)
      key = i.zero? ? [owner,:singleton,method] : [relation,:instance,method]
      decls = index[key]
      if method == :distinct
        {method:,axiom:"ordinary QueryMethods#distinct keeps the row type"}
      else
        return unless decls.size == 1
        options = decls.first.last.overloads.map(&:method_type).select { _1.type.return_type.to_s == relation }
        return if options.empty?
        if Prism::SymbolNode === arg
          associations = model.fetch("associations").select { _1["name"] == arg.unescaped }
          return unless associations.size == 1 && associations.first["held"] == false
          {method:,association:associations.first,receiver:key.first}
        else
          {method:,sql:arg.unescaped,receiver:key.first,axiom:"accepted SQL join/filter preserves the receiver model on normal exit"}
        end
      end
    end
    {owner:,name:,proof:,relation:}
  end
end

if $PROGRAM_NAME == __FILE__
  root,out = ARGV
  raise if File.exist?(out)
  src = "#{root}/sig/sigfactory"
  facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
  models = facts["models"].to_h { [_1["name"],_1] }
  peer = ENV["RELATION_METHODS"] && JSON.parse(File.read(ENV.fetch("RELATION_METHODS")))
  rows = Inventory.measure(root,src)
  index = Inventory.index(src)
  FileUtils.cp_r(root,out)
  changes = rows.filter_map do |r|
    next unless r[:sha] == facts["inputs"]["files"][r[:path]]
    proof = TaskScope.derive(r,models[r[:key].first.delete_prefix("::")],index)
    next unless proof
    if peer
      witness = RelationOrigin.match(peer,r,proof)
      next unless witness
      proof = proof.merge(peer:witness,peer_sha:Digest::SHA256.file(ENV.fetch("RELATION_METHODS")).hexdigest)
    end
    path = "#{out}/sig/sigfactory/#{r[:file]}"
    text = File.read(path)
    raise unless text.scan(r[:decl]).size == 1 && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+proof[:relation])
    RBS::Parser.parse_signature(text)
    File.write(path,text)
    proof.merge(r.slice(:sha,:path,:site,:body))
  end
  File.write("#{out}/scope.json",JSON.pretty_generate({verified:false,changes:,
    requires:"ordinary AR queries, no shadowed relation methods or custom dispatch; successful SQL only",
    revoke:"rebuild from original RBS on scope, model, association, or method changes"}))
  p changes.map { _1.values_at(:owner,:name) }
end
