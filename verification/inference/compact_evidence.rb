# frozen_string_literal: true
require_relative "call_alignment"

module CompactEvidence
  module_function

  # The two exports must come from one project snapshot. Preserve the
  # original call status and require the detailed declaration independently.
  def match(op,source,rows,detail,input)
    return unless op.name == :compact && detail && detail["status"] == "typed"
    return unless input.match?(/\A::Array\[::(?:Integer|String)\?\]\z/)
    found = rows.select { _1[:name].to_s == "compact" && _1[:line] == op.message_loc.start_line }
    return unless found.one?
    row = found.first
    return unless row[:path] == detail["path"] && row[:kind].to_s == "unknown" && row[:reached] == []
    key = [op.location.start_offset,op.location.end_offset,"compact"]
    mapped,_ = CallAlignment.group(detail.fetch("calls"),CallAlignment.index(source))
    lines = mapped.fetch(key,[])
    return unless lines.one?
    call = lines.first
    return unless call["node"] == "send" && call["kind"] == "typed" && call["method_decls"] == ["::Array#compact"]
    return unless row[:receiver_type] == call["receiver_type"]
    expected = input.sub("?","")
    return unless call["return_type"] == expected && [input,input.sub(/\[(.+)\?\]/,'[(\1 | nil)]')].include?(call["receiver_type"])
    {offset:op.message_loc.start_offset,target:"::Array#compact",original:row[:kind],declaration:call,
     source:Digest::SHA256.hexdigest(source),path:detail["path"]}
  end
end
