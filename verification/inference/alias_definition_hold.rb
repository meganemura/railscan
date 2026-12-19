# frozen_string_literal: true
# Research only. A directly recorded owner may also replace its own
# implementation. Unknown hosts and singleton methods need separate proof.
module AliasDefinitionHold
  def affected(rows,calls)
    reasons,lines = super
    rows.each do |row|
      next if row.singleton || !row.owner
      host = row.owner.delete_prefix("::")
      reason = matching(host,row.name) or next
      key = [row.path,row.line]
      last = @ends[key] or next
      reasons[key] = "#{reason} may replace the definition of #{host}##{row.name}"
      (row.line..last).each { |n| lines << [row.path,n] }
    end
    [reasons,lines]
  end
end
