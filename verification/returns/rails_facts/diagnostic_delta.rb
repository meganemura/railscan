# frozen_string_literal: true

require "json"

module RailsFacts
  module DiagnosticDelta
    module_function

    def subtract(left,right)
      counts = right.map { _1.first(3) }.tally
      left.reject do |row|
        key = row.first(3)
        counts.fetch(key,0).positive? && (counts[key] -= 1)
      end
    end

    def compare(old,now)
      %w[sources libs checker].each { |k| raise "different #{k}" unless old.fetch(k) == now.fetch(k) }
      before,after = [old,now].map { |doc| doc.fetch("calls").group_by { _1.first(4) } }
      changes = Hash.new { |h,k| h[k] = [] }
      (before.keys | after.keys).each do |key|
        a,b = before.fetch(key,[]),after.fetch(key,[])
        next if a == b
        if !a.one? || !b.one?
          changes[:positions] << [key,a,b]
          next
        end
        left,right = a.first,b.first
        removed = Array(left[4]) - Array(right[4])
        changes[:lost_declaration] << [key,removed] unless removed.empty?
        next if left.last == right.last
        category = if left.last == "untyped" && right.last && !right.last.include?("untyped")
                     :gain
                   elsif left.last && !left.last.include?("untyped")
                     :changed_concrete
                   else
                     :other
                   end
        changes[category] << [key,left.last,right.last]
      end
      a,b = old.fetch("diagnostics"), now.fetch("diagnostics")
      changes[:added] = subtract(b,a)
      changes[:removed] = subtract(a,b)
      {totals:[a.size,b.size],calls:[old["calls"].size,now["calls"].size],counts:changes.transform_values(&:size),changes:}
    end
  end
end

if $PROGRAM_NAME == __FILE__
  result = RailsFacts::DiagnosticDelta.compare(*ARGV.take(2).map { JSON.parse(File.read(_1)) })
  File.open(ARGV.fetch(2),"wx") { _1.write(JSON.pretty_generate(result)) }
  p [ARGV.last,result[:totals],result[:counts]]
end
