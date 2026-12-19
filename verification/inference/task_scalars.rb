# frozen_string_literal: true
require "prism"
# Narrow, opt-in contract. A single ungrouped numeric aggregate on a
# typed integer column, standard select_one, String lookup and core to_i.
module TaskScalars
  module_function
  def origin(write)
    return unless Prism::LocalVariableWriteNode === write
    cast = write.value
    if ENV["TASK_ENV_READ"] == "1" && Prism::CallNode === cast && cast.name == :[] &&
        Prism::ConstantReadNode === cast.receiver && cast.receiver.name == :ENV &&
        !cast.block && !cast.safe_navigation? && cast.arguments&.arguments&.one? &&
        Prism::StringNode === cast.arguments.arguments.first
      return {env_read:true,line:write.location.start_line,offset:write.location.start_offset,source:write.slice}
    end

    return unless Prism::CallNode === cast && cast.name == :to_i && !cast.arguments && !cast.block && !cast.safe_navigation?
    key = cast.receiver
    return unless Prism::CallNode === key && key.name == :[] && !key.block && !key.safe_navigation?
    keys = key.arguments&.arguments
    return unless keys&.size == 1 && Prism::StringNode === keys.first
    query = key.receiver
    return unless Prism::CallNode === query && query.name == :select_one && !query.block && !query.safe_navigation?
    return unless query.receiver&.slice == "ActiveRecord::Base.connection"
    args = query.arguments&.arguments
    return unless args&.size == 1 && Prism::StringNode === args.first
    sql = args.first.unescaped
    case sql
    when /\ASELECT (MAX|MIN)\(([a-z_]\w*)\) AS ([a-z_]\w*) FROM ([a-z_]\w*);?\z/
      function,column,label,table = Regexp.last_match.captures
    when /\ASELECT PERCENTILE_CONT\(0\.\d+\) WITHIN GROUP\(ORDER BY ([a-z_]\w*)\) FROM ([a-z_]\w*);?\z/
      column,table = Regexp.last_match.captures
      function,label = "PERCENTILE_CONT","percentile_cont"
    else
      return
    end
    return unless keys.first.unescaped == label
    {line:write.location.start_line,source:write.slice,table:,column:,function:,label:}
  end

  def resolve(origin,models)
    if origin[:env_read]
      return {origin:,domain:"::String | nil",requires:"core ENV#[] and unshadowed ENV, ordinary ActiveJob scalar transport; missing keys yield nil, no external value observed"}
    end
    matches = models.select { _1["table"] == origin[:table] }
    return if matches.empty?
    fields = matches.map { |m| m["attributes"].find { _1["name"] == origin[:column] } }
    return unless fields.all? { _1 && _1["reads"] == "::Integer" && _1["type"].end_with?("Integer") }
    {origin:,fields:,domain:"::Integer",requires:"standard numeric aggregate over the specified table, adapter scalar or nil, normal core to_i"}
  end
end
