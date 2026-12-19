# frozen_string_literal: true
require "json"
require "digest"

module ComplementSlots
  module_function
  def compare(report,ledger,tsv,boot)
    raise "boot mismatch" unless boot && [report,ledger].all? { _1.fetch("boot")==boot }
    missing = tsv.lines(chomp:true).map do |line|
      owner,kind,name,slot,extra = line.split("\t",-1)
      raise line unless !extra && owner.start_with?("::") && %w[true false].include?(kind) && !name.empty?
      raise line unless slot=="result" || slot.match?(/\Aparam:.+\z/)
      [owner,kind=="true",name,slot=="result" ? "return" : slot.delete_prefix("param:")]
    end
    raise "no missing rows" if missing.empty?
    gains = report.fetch("delta").select { |r| r["kind"]=="gain" && r["now"].first && !r["old"].first }.group_by { _1.fetch("key") }
    evidence = ledger.fetch("evidence").group_by { _1.fetch("key") }
    rows = missing.tally.map do |key,n|
      owner,single,name, = key
      hits = gains.fetch(key,[])
      entries = evidence.fetch([owner.delete_prefix("::"),single ? "singleton" : "instance",name],[])
      state = if hits.empty?
        "missing"
      elsif n!=1 || hits.size!=1 || entries.size!=1 || entries.first["boot"]!=boot
        "ambiguous"
      else
        "candidate"
      end
      item = {key:,n:,state:}
      item.merge!(gain:hits.first,evidence:entries.first) if state=="candidate"
      item
    end
    {boot:,inventory:Digest::SHA256.hexdigest(tsv),denominator:report.fetch("runs").last.fetch("summary").fetch("slots"),
     missing:missing.size,candidates:rows.count { _1[:state]=="candidate" },rows:}
  end
end
if $PROGRAM_NAME == __FILE__
  report,ledger,inventory,boot,output = ARGV
  result = ComplementSlots.compare(JSON.parse(File.read(report)),JSON.parse(File.read(ledger)),File.read(inventory),boot)
  File.open(output,"wx") { _1.write(JSON.generate(result)) }
  p result.except(:rows)
end
