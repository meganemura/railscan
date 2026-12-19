# frozen_string_literal: true
# Intersect a syntax inventory with independently aligned positions.
# Never change a type or count a name match as a gain.
require "json"
require "digest"

module BranchPositions
  module_function

  def join(ledger,syntax,lexical,boot)
    raise "wrong boot" unless boot.match?(/\A[0-9a-f]{64}\z/) && lexical.fetch("facts") == boot && ledger.fetch("facts") == boot
    sites = syntax.group_by { _1.fetch_values("path","line","definition") }
    defs = lexical.fetch("rows").group_by { _1.fetch_values("owner","singleton","name") }
    methods = ledger.fetch("methods")
    by_key = methods.group_by { _1.fetch("key") }
    used = {}
    rows = methods.map do |method|
      key = method.fetch("key")
      group = defs[key]
      location = method["location"]
      owner,singleton,name = key
      reason = if method["binding"] != "matched" || !location
        "unmatched"
      elsif by_key.fetch(key).size != 1 || !group&.one?
        "nonunique_or_absent"
      elsif singleton
        "singleton"
      else
        row = group.first
        path,line,sha = location
        candidates = sites[[path,line,name]]
        if !row["checked"] || row["hold"] || lexical.fetch("checked")[path] != sha
          "unchecked"
        elsif location != [row["path"],row.fetch("site").first,row["sha"]]
          "identity_mismatch"
        elsif !candidates&.one?
          "other_or_ambiguous"
        elsif candidates.first["file_sha"] != sha
          "stale_source"
        elsif candidates.first.fetch("barriers").any?
          "syntax_barrier"
        else
          "candidate"
        end
      end
      fields = method.fetch("fields")
      returns = fields.select { _1.fetch("param").nil? }
      reason = "nonunique_return" if reason == "candidate" && !returns.one?
      fields.map do |field|
        status = if field.fetch("param")
          "input"
        elsif reason != "candidate"
          reason
        elsif !field["index"] || %w[ambiguous_param duplicate_decision unmapped].include?(field["status"])
          "unmapped"
        else
          index = field.fetch("index")
          slot = ledger.fetch("source").fetch(index)
          identity = [[owner,"instance",name],path,sha,row.fetch("site"),row.fetch("params").size]
          raise "source mismatch" unless index >= 0 && slot.fetch("index") == index && JSON.parse(slot.fetch("id")) == identity &&
            slot.fetch("match") == [key,nil,field.fetch("status"),"matched"]
          raise "reused" if used[index]
          used[index] = true
          field.fetch("typed") ? "already_typed" : "needs_dispatch"
        end
        {key:,location:,index:field["index"],status:,typed:field.fetch("typed")}
      end
    end.flatten
    summary = ledger.fetch("summary")
    raise "denominator" unless rows.size == summary.fetch("slots") && rows.count { _1[:typed] } == summary.fetch("derived")
    {boot:,summary:,groups:rows.map { _1[:status] }.tally,rows:,verified:false}
  end
end
if $PROGRAM_NAME == __FILE__
  ledger,syntax,lexical,facts = ARGV
  puts JSON.generate(BranchPositions.join(JSON.parse(File.read(ledger)),File.readlines(syntax).map { JSON.parse(_1) },
    JSON.parse(File.read(lexical)),Digest::SHA256.file(facts).hexdigest))
end
