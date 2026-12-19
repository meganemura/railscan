# frozen_string_literal: true

module HostProjection
  module_function

  # Only use a database constraint with an independent witness that this
  # value was loaded from that column and has not been replaced since.
  def result(origin, host: nil, loaded_column: false, stable_since_load: false)
    rows = origin.fetch(:witnesses)
    rows = rows.select { _1[:host] == host } if host
    return if rows.empty? || (host && !rows.one?)
    return unless rows.all? { _1[:attribute].values_at("reads","type") == ["::String","ActiveModel::Type::String"] }
    if loaded_column && stable_since_load && rows.all? { _1[:attribute]["null"] == false }
      "::String"
    else
      "::String?"
    end
  end

  def derive(fn,owner,spaces,models,evidence)
    return unless fn.body.body.one? && !fn.parameters
    call = fn.body.body.first
    return unless Prism::CallNode === call && !call.safe_navigation? && !call.block &&
      call.arguments&.arguments&.one?
    receiver = call.receiver
    return unless Prism::CallNode === receiver && receiver.name == :class && Prism::SelfNode === receiver.receiver &&
      !receiver.block && !receiver.arguments && !receiver.safe_navigation?
    arg = call.arguments.arguments.first
    return unless Prism::CallNode === arg && !arg.receiver && !arg.block && !arg.arguments
    hosts = spaces.values.flatten.select { _1["includes"].include?(owner) }
    return if hosts.empty?
    witnesses = hosts.map do |host|
      candidates = models.select { _1["name"] == host["name"] }
      return unless candidates.one? && host["prepends"].empty?
      model = candidates.first
      target = model["class_method_owners"][call.name.to_s]
      return unless target && !target["singleton"] && host["extends"].include?(target["owner"])
      parent = evidence.select { _1[:key] == [target["owner"],"instance",call.name.to_s] }
      return unless parent.one? && parent.first[:origin][:parameter] &&
        parent.first[:origin][:types].sort == ["::String","Input"]
      return if host["defined_methods"].any? { !_1["singleton"] && [arg.name.to_s,"class"].include?(_1["name"]) }
      attrs = model["attributes"].select { _1["name"] == arg.name.to_s }
      return unless attrs.one? && attrs.first.values_at("reads","type") == ["::String","ActiveModel::Type::String"]
      {host:host["name"],target:,attribute:attrs.first,parent:parent.first[:source]}
    end
    {witnesses:,site:call.location.start_offset,read:arg.location.start_offset,
      assumes:"complete includers, stable lookup, ordinary attribute readers, nil possible on unsaved or mutated persisted instances; narrow only with a non-null column load and no intervening change, including callbacks and alias writes"}
  end
end
