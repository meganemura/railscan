# frozen_string_literal: true
require "json"
require "digest"
module CombinedJoin
  module_function
  def link(bridge,lexical,positions)
    records = lexical.fetch("rows").group_by { _1.fetch_values("owner","singleton","name") }
    changes = %w[return arg].flat_map { positions.fetch(_1).fetch("rows") }.group_by(&:first)
    source = bridge.fetch("source")
    used = {}
    rows = bridge.fetch("methods").map do |method|
      key = method.fetch("key")
      owner,single,name = key
      defs = records.fetch(key,[])
      row = defs.first if defs.one?
      slots = method.fetch("fields").map do |field|
        i = field["index"]
        slot = i && source.fetch(i)
        param = field.fetch("param")
        reason = if method.fetch("binding") != "matched" then method["binding"]
                 elsif !row then "nonunique_or_absent"
                 elsif row["hold"] then row["hold"]
                 elsif !slot then "unmapped"
                 elsif %w[ambiguous_param duplicate_decision unmapped].include?(field.fetch("status")) then field["status"]
                 end
        unless reason
          kind = single ? "singleton" : "instance"
          args = row.fetch("params")
          refs = args.select { _1["name"] == param }
          ordinal = param ? (refs.first["index"] if refs.one?) : args.size
          id = [[owner,kind,name],*row.fetch_values("path","sha","site"),ordinal]
          label = [param ? "arg" : "return",owner,kind,name,row["path"],row["site"],ordinal]
          match = changes.fetch(label,[])
          reason = if !ordinal || slot["index"] != i || JSON.parse(slot.fetch("id")) != id ||
              method["location"] != [row["path"],row["site"].first,row["sha"]] ||
              slot["match"] != [key,param,field["status"],"matched"]
            "identity_mismatch"
          elsif !match.one?
            "no_unique_position"
          else
            candidate = match.first
            raise "position reused" if used[label]
            used[label] = true
            case candidate[1]
            when "gained"
              proposed = candidate.last.first
              if !field["typed"] then "conditional"
              elsif field["type"] == proposed then "already_present"
              else "conflict"
              end
            else candidate[1]
            end
          end
        end
        field.merge("stage"=>reason,"stage_type"=>candidate&.last&.first)
      end
      method.merge("fields"=>slots)
    end
    fields = rows.flat_map { _1["fields"] }
    raise "denominator changed" unless fields.size == bridge.dig("summary","slots") &&
      fields.count { _1["typed"] } == bridge.dig("summary","derived")
    {verified:false,summary:bridge["summary"],stage:fields.map { _1["stage"] }.tally,methods:rows,
      outside:changes.reject { |key,_| used.key?(key) }.values.flatten(1),storage:positions.fetch("ivar")}
  end
end
if $PROGRAM_NAME == __FILE__
  bridge,rows,positions,out = ARGV
  files = [bridge,rows,positions]
  result = CombinedJoin.link(*files.map { JSON.parse(File.read(_1)) })
  result[:inputs] = files.map { Digest::SHA256.file(_1).hexdigest }
  File.open(out,"wx") { _1.write(JSON.pretty_generate(result)) }
  p result[:stage]
end
