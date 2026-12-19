# frozen_string_literal: true

require_relative "writer_audit"
require_relative "snapshot_replay"

module Inference
  module WriterReplay
    module_function

    def compare(audit)
      rows = audit.fetch(:writers).values.select { _1[:projection] }
      asked = ShopStrings.requests(rows).map do |request|
        row = audit[:writers].fetch(request[:id])
        request.merge(row.slice(:line, :projection))
      end
      snapshots = ShopStrings.observe(asked, evidence: true)
      delta = SnapshotReplay.check(*snapshots.values_at("before", "after", "reread"))
      { delta:, snapshots: }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  audit = Inference::WriterAudit.scan(ARGV.fetch(0))
  puts JSON.pretty_generate(audit.merge(Inference::WriterReplay.compare(audit)))
end
