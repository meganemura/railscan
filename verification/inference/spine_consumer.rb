# frozen_string_literal: true
module SpineConsumer
  module_function

  def project(cache,report,source,dir,text,empty:false)
    return unless cache[:proof][:spine][:source] == Digest::SHA256.hexdigest(source)
    one = lambda do |name|
      hits = report[:calls].select { _1[:name].to_s == name }
      hits.first if hits.one?
    end
    map = one.call("map")
    return unless map && map[:reached].sort == %w[::Array#map ::Enumerable#map]
    cls = Prism.parse(source).value.statements.body.first
    defs = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    wrapper = defs.find { |fn| fn.body.body.one? && Prism::CallNode === fn.body.body.first && fn.body.body.first.name == :map }
    return unless wrapper
    expr = wrapper.body.body.first
    return unless RelationSpine.ordinary?(expr.receiver) && !expr.receiver.receiver && expr.receiver.name == cache[:reader] &&
      !expr.arguments && !expr.safe_navigation? && Prism::BlockNode === expr.block && expr.block.body.body.one?
    params = expr.block.parameters&.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds
    send = expr.block.body.body.first
    return unless RelationSpine.ordinary?(send) && !send.receiver && send.arguments&.arguments&.one?
    local = send.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === local && local.name == params.requireds.first.name
    callee = defs.find { _1.name == send.name }
    return unless callee && callee.body.body.one? && callee.parameters&.requireds&.one?
    test = callee.body.body.first
    return unless RelationSpine.ordinary?(test) && !test.arguments && test.name == :present? &&
      Prism::LocalVariableReadNode === test.receiver && test.receiver.name == callee.parameters.requireds.first.name
    call = one.call(send.name.to_s)
    return unless call && call[:reached] == ["::#{cls.constant_path.slice}##{send.name}"] && call[:arguments].size == 1
    type = call[:arguments].first.last
    elements = cache[:values]
    if empty
      return unless cache[:extra].empty? && cache[:writes].size == 2 && elements == cache[:proof][:normal].sort
      elements = elements - cache[:proof][:helper].last
    end
    members = elements.map do |v|
      v[/\A::Array\[(::\w+)\]\z/,1] || v[/\A(::\w+)::ActiveRecord_Relation\z/,1]
    end
    return unless members.all? && type.delete_prefix("(").delete_suffix(")").split(" | ").sort == members.uniq.sort
    core = File.read(File.join(dir,"active_record/core.rbs"))
    return unless core.include?("def present?: () -> true")
    fresh = text.sub("private def #{send.name}: (untyped ", "private def #{send.name}: (#{type} ")
    return if fresh == text
    fresh = fresh.sub(/(private def #{send.name}: .* -> )untyped$/) { $1+"true" }
      .sub(/(def #{wrapper.name}: .* -> )untyped$/) { $1+"::Array[true]" }
    RBS::Parser.parse_signature(fresh)
    {text:fresh,call:,map:,members:,contract:Digest::SHA256.hexdigest(core),at:send.message_loc.start_offset,
      requires:"all private entries from this block, no external collection mutation, all model arms reach Core#present?, standard map"}
  end
end
