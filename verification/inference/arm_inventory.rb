# frozen_string_literal: true
require "json"
require "digest"
require "csv"

# Join independent arms by a boot-scoped slot, never by a signature alone.
module ArmInventory
  module_function
  HEADER = %w[owner singleton method slot id premise type kind peer comparison].freeze
  def rows(projection,ledger,peer=[])
    boot = projection.fetch("boot")
    raise "boot" unless boot == ledger.fetch("boot")
    evidence = ledger.fetch("evidence").group_by { _1.fetch("key") }
    others = peer.group_by { _1.take(4) }
    raise "ambiguous peer" unless others.values.all?(&:one?)
    rows = projection.fetch("delta").map do |d|
      owner,singleton,name,slot = d.fetch("key")
      key = [owner,singleton.to_s,name,slot]
      origin = evidence.fetch([owner.delete_prefix("::"),singleton ? "singleton" : "instance",name])
      raise "ambiguous premise" unless origin.one? && origin.first.fetch("boot") == boot
      id = "B"+Digest::SHA256.hexdigest(JSON.generate([boot,*key]))[0,12]
      premise = "P"+Digest::SHA256.hexdigest(JSON.generate(origin.first))[0,16]
      other = others[key]&.first
      type = d.fetch("now").last
      status = if other
        other[6] == type ? "same_text" : "review"
      else
        "pending"
      end
      [*key,id,premise,type,d.fetch("kind"),other&.at(4),status]
    end
    raise "collision" unless rows.map { _1[4] }.uniq.size == rows.size
    rows.sort
  end
end

if $PROGRAM_NAME == __FILE__
  projection,ledger,out,peer = ARGV
  data = JSON.parse(File.read(projection))
  prefix = ["boot",data.fetch("boot")]
  other = peer ? File.readlines(peer,chomp:true).map { _1.split("\t",-1) } : []
  raise "incompatible peer" if peer && (other.shift != prefix || other.shift != ArmInventory::HEADER)
  rows = ArmInventory.rows(data,JSON.parse(File.read(ledger)),other)
  File.open(out,"w") do |file|
    file.puts prefix.join("\t"), ArmInventory::HEADER.join("\t")
    rows.each { |r| raise if r.any? { _1.to_s.match?(/[\t\r\n]/) }; file.puts r.join("\t") }
  end
  p [rows.size,rows.map { _1[7] }.tally,rows.map(&:last).tally]
end
