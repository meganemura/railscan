# frozen_string_literal: true

module ConstructorPartition
  module_function
  def solve(root,rows,calls,proof)
    snapshot = JSON.parse(File.read(ENV.fetch("CTOR_HOSTS")))
    return unless snapshot["facts"] == Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest
    evidence = []
    calls.each do |call|
      next unless call.reached.empty?
      return if call.receiver
      defs = rows.select { |row| row[:path] == call.path && row[:site].first <= call.line && row[:node].location.end_line >= call.line }
      return unless defs.one?
      row = defs.first
      owner,kind,_ = row[:key]
      body = row[:node].body
      return unless kind == :instance && Prism::StatementsNode === body && body.body.one?
      op = body.body.first
      return unless CountRegion.ordinary?(op) && op.name == :new && !op.receiver && op.location.start_line == call.line
      hosts = snapshot["hosts"][owner.delete_prefix("::")]
      return unless hosts&.any?
      evidence << {call:call.to_h,source:row.values_at(:path,:sha,:site),hosts:}
    end
    proof << {partition:evidence,boot:Digest::SHA256.file(ENV.fetch("CTOR_HOSTS")).hexdigest,
      requires:"all class receivers including external, historical and anonymous hosts accounted for; replay after changes"}
    evidence.flat_map { _1[:hosts] }.uniq
  end
end
