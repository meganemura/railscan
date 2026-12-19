# frozen_string_literal: true
require_relative "role_contracts"

module ActionArguments
  module_function

  def direct(body)
    return [] unless Prism::StatementsNode === body
    body.body.flat_map do |node|
      if Prism::IfNode === node || Prism::UnlessNode === node
        direct(node.statements) + (Prism::IfNode === node && Prism::ElseNode === node.subsequent ? direct(node.subsequent.statements) : [])
      else
        [node]
      end
    end
  end

  def params(row)
    p = row[:fn].parameters
    return unless p && p.requireds == p.compact_child_nodes && p.requireds.all? { Prism::RequiredParameterNode === _1 }
    p.requireds.map(&:name)
  end

  def deliveries(row,rows,roles,env,context)
    body = row[:fn].body
    calls = direct(body)
    if Prism::StatementsNode === body
      body.body.grep(Prism::BeginNode).each { calls.concat(direct(_1.statements)) }
    end
    calls.grep(Prism::CallNode).filter_map do |op|
      next unless %i[deliver_later deliver_now].include?(op.name) && !op.block && !op.arguments
      call = op.receiver
      next unless Prism::CallNode === call && Prism::ConstantReadNode === call.receiver && !call.block
      key = [call.receiver.name.to_s,:instance,call.name]
      proof = roles[key]
      next unless proof && proof[:role] == "ActionMailer::Base"
      action = rows.fetch(key)
      names = params(action) or next
      args = call.arguments&.arguments
      next unless args && args.size == names.size && args.none? { |n| Prism::SplatNode === n }
      bindings = {}
      args.zip(names).each do |arg,name|
        if Prism::SelfNode === arg && env[:self]
          bindings[name] = env[:self]
        elsif Prism::LocalVariableReadNode === arg && arg.depth.zero? && env[arg.name]
          next if row[:fn].breadth_first_search { |n| n.type.to_s.start_with?("local_variable_") &&
            !n.is_a?(Prism::LocalVariableReadNode) && n.name == arg.name }
          bindings[name] = env[arg.name]
        end
      end
      stores = {}
      action[:fn].body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
        arg = write.value
        next unless Prism::LocalVariableReadNode === arg && bindings[arg.name]
        next if action[:fn].breadth_first_search { |n| n.type.to_s.start_with?("local_variable_") &&
          !n.is_a?(Prism::LocalVariableReadNode) && n.name == arg.name }
        stores[write.location.start_offset] = [write.name,bindings[arg.name]]
      end
      {context:,site:NormalTailGraph.site(row,op),action:proof,args:bindings,unknown:names-bindings.keys,
        stores:,verified:false,requires:"exact mailer action resolution and successful delivery; unchanged arguments through callbacks and GlobalID"}
    end
  end

  def model_inputs(rows,models,roles)
    rows.values.flat_map do |row|
      owner,kind,_ = row[:key]
      next [] unless kind == :instance && models.include?(owner)
      deliveries(row,rows,roles,{self:"::#{owner}"},row.except(:fn))
    end
  end
end
