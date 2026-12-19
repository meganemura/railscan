# frozen_string_literal: true
require_relative "bridge133"

module Dispatch133
  extend self
  def read_manifest(path)
    raw = File.binread(path)
    raise "manifest changed" unless Digest::SHA256.hexdigest(raw) ==
      "02006ac3b2e8dd0dc48b6c82bb432377810bb876725be1c7fa1adc6bd3769360"
    JSON.parse(raw)
  end
  def compare(rows,manifest,dispatch=nil)
    controllers = rows.select { _1[:path].start_with?("app/controllers/") }
    raise "wrong controller denominator" unless controllers.size == 262
    proposed = manifest.fetch("results")
    raise unless manifest.fetch("revision") == "75c67854" && proposed.size == 53
    lookup = proposed.to_h { [_1.take(4),_1] }
    raise unless lookup.size == proposed.size
    actual = dispatch&.fetch("rows")&.to_h { |d| [d.fetch_values("path","byte","owner","name"),d] }
    raise if actual && (actual.size != 262 || dispatch["rows"].size != 262)
    result = controllers.map do |r|
      n = r[:node]
      owner,kind,name = r[:key]
      key = [r[:path],n.name_loc.start_offset,owner,name]
      d = actual&.fetch(key)
      args = (n.parameters&.compact_child_nodes || []).map { [_1.type.to_s,_1.location.start_offset,_1.name&.to_s] }
      if d
        raise "site changed" unless d.fetch_values("kind","line","def_byte","arguments","sha") ==
          [kind,*r[:site].take(2),args,r[:sha]]
      end
      proposal = lookup.delete(key)
      ret = r[:slots].last
      generated = nil
      if proposal
        m = RBS::Parser.parse_signature("class #{owner}\n  #{proposal[5]}\nend\n").last.first.members.first
        raise unless m.kind.to_s == kind && m.name.to_s == name && m.overloads.one?
        generated = m.overloads.first.method_type.type.return_type.to_s
        raise "changed type" if d && d["proposed"] && d["proposed"] != generated
      end
      if d
        if generated
          raise "dependency mismatch" unless d.fetch("dependencies") == proposal[6]
          if %w[added refined duplicate].include?(d.fetch("status"))
            raise "invalid dispatch" unless d.fetch("proposed") == generated &&
              dispatch.fetch("mode") == "conditional" && (proposal[6] & dispatch.fetch("blocked")).empty?
          end
        else
          raise "extra dispatch" unless d.fetch("status") == "no_proposal"
        end
      end
      label = if !generated
        ret[:proposal] ? "third_only" : "neither"
      elsif !ret[:proposal] then "fourth_only"
      elsif ret[:proposal] == generated then "same_result"
      else "different_result"
      end
      {index:ret[:index],key:key,type:generated,third:ret[:proposal],label:label,
        dependencies:proposal&.fetch(6),status:d&.fetch("status")}
    end
    raise unless lookup.empty?
    raise "totals" if dispatch && result.map { _1[:status] }.tally != dispatch.fetch("totals")
    result
  end

  # Reserve observed proposals, never infer new types from a dispatch status.
  def attach(input,report)
    proposals = report.select { _1[:type] }.to_h { [_1[:index],_1] }
    input[:reserved] = proposals.keys
    input[:groups].each do |g|
      g[:slots].each do |slot|
        r = proposals[slot[:index]]
        next unless r
        g[:dependencies] |= r[:dependencies]
        next if %w[added refined duplicate].include?(r[:status]) && r[:type] == slot[:proposed]
        g[:matched] = false
        g[:held] << "dispatch_#{r[:status]}_#{r[:label]}"
      end
    end
    input
  end
end
if $PROGRAM_NAME == __FILE__
  root,file,out,dispatch = ARGV
  report = Dispatch133.compare(Bridge133.inventory(root),Dispatch133.read_manifest(file),
    dispatch && JSON.parse(File.read(dispatch)))
  File.open(out,"wx") { _1.puts JSON.generate(report) }
  p report.map { _1[:label] }.tally
end
