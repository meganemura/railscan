# frozen_string_literal: true
require_relative "conditional_report"

# Only terminal expressions are propagated. Keep the distinct runtime
# roles (validated record, mailer action) with each call site.
module RoleContracts
  module_function
  def index(file)
    grouped = Hash.new { |h,k| h[k] = [] }
    JSON.parse(File.read(file)).fetch("contracts").each do |contract|
      contract.fetch("typed").each do |member|
        next unless %w[ActiveModel::Validations ActiveModel::Errors ActionMailer::Base].include?(member["owner"])
        grouped[[member["owner"],member["name"].to_sym]] <<
          {member:,digest:Digest::SHA256.hexdigest(JSON.generate(contract)),assumed:contract["assumed"]}
      end
    end
    grouped.filter_map do |key,items|
      next unless items.one? && !items.first[:member]["partial"]
      type = items.first[:member]["type"].split(" -> ").last
      next unless type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
      [key,items.first.merge(type:)]
    end.to_h
  end

  def expression(op,row,role,api)
    return unless Prism::CallNode === op && !op.block && !op.safe_navigation? && !op.attribute_write?
    receiver = op.receiver
    if receiver && !(Prism::SelfNode === receiver)
      from = expression(receiver,row,role,api) or return
      role = from[:type].delete_prefix("::")
    end
    proof = api[[role,op.name]] or return
    args = op.arguments&.arguments.to_a
    return if args.any? { |n| %i[splat_node forwarding_arguments_node].include?(n.type) }
    case op.name
    when :mail
      return unless args.size <= 1
    when :errors,:message
      return unless args.empty?
    when :add
      return unless (1..2).cover?(args.reject { |n| Prism::KeywordHashNode === n }.size)
    else return
    end
    proof.merge(site:NormalTailGraph.site(row,op),from:)
  end

  def exits(n,row,role,api)
    if Prism::IfNode === n || Prism::UnlessNode === n
      a = exits(n.statements&.body&.last,row,role,api) or return
      other = Prism::IfNode === n ? n.subsequent : n.else_clause
      return a+[{type:"nil",implicit:n.location.start_offset}] unless other
      other = other.statements&.body&.last if Prism::ElseNode === other
      b = exits(other,row,role,api) or return
      return a+b
    end
    direct = expression(n,row,role,api)
    return [direct] if direct
    literal = ShadowIndependence.exits(n) or return
    literal.map { |type,at| {type:,literal:at} }
  end

  def solve(rows,models,api)
    rows.filter_map do |key,row|
      next unless key[1] == :instance
      role = if models.include?(key.first)
        "ActiveModel::Validations"
      elsif row[:path].include?("/app/mailers/")
        "ActionMailer::Base"
      end
      next unless role
      fn = row[:fn]
      next unless Prism::StatementsNode === fn.body
      nodes = [fn]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      next if nodes.drop(1).any? { |n| %i[def_node lambda_node begin_node ensure_node].include?(n.type) }
      values = [*nodes.grep(Prism::ReturnNode),fn.body.body.last].uniq.map { exits(_1,row,role,api) }
      next if values.any?(&:nil?)
      leaves = values.flatten(1)
      next unless leaves.any? { _1[:site] }
      [key,row.except(:fn).merge(role:,leaves:,types:leaves.map { _1[:type] }.uniq,verified:false,
        requires:"exact boot role and dispatch, active contract guards, mailer action processing only")]
    end.to_h
  end
end
