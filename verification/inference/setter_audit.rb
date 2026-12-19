# frozen_string_literal: true
require_relative "setter_bridge"
require "json"

module SetterAudit
  module_function

  def run(root,tsv,plans,ledger,boot,manifest:nil)
    header,*rows = tsv.lines(chomp:true).map { _1.split("\t",-1) }
    raise "unexpected slot table" unless header == %w[owner singleton name slot type place] &&
      rows.all? { _1.size == header.size }
    candidates = Hash.new { |h,k| h[k] = [] }
    # Trust only a table receipt supplied separately by the producer.
    bound = manifest && manifest["boot"] == boot &&
      manifest["table"] == Digest::SHA256.hexdigest(tsv) && manifest["slots"] == rows.size
    grouped = ledger.fetch("rows").group_by { _1.fetch("site").first }
    paths = grouped.keys
    holds = []
    holds << :unbound_table unless bound
    holds << :boot_mismatch unless boot && plans["boot"] == boot && ledger["boot"] == boot
    paths.grep(/\Aapp\/.*\.rb\z/).each do |path|
      file = File.realpath(File.join(root,path))
      raise "outside source" unless file.start_with?(File.realpath(root)+"/")
      source = File.read(file)
      local = grouped.fetch(path)
      sha = Digest::SHA256.hexdigest(source)
      if local.any? { _1["site"][1] != sha }
        holds << [:source_mismatch,path]
        next
      end
      SetterBridge.derive(source,path,plans,ledger.merge("rows"=>local),boot).each do |proof|
        owner,name = proof.fetch(:key)
        candidates[[owner,"false",name.to_s,"return"]] << proof.merge(path:)
      end
    end
    counts = rows.map { _1.first(4) }.tally
    results = rows.map do |row|
      key = row.first(4)
      matches = candidates.fetch(key,[])
      status = if matches.empty?
        "no_evidence"
      elsif counts[key] != 1 || !matches.one?
        "ambiguous"
      elsif !bound
        "unbound_table"
      elsif row[4] == "untyped"
        "candidate"
      elsif row[4] == matches.first[:type]
        "duplicate"
      else
        "conflict"
      end
      {row:,status:,matches:}
    end
    {boot:,table:Digest::SHA256.hexdigest(tsv),slots:rows.size,counts:results.map { _1[:status] }.tally,
      results:,holds:,unmatched:candidates.keys-counts.keys,verified:false,rename:false}
  end
end

if __FILE__ == $PROGRAM_NAME
  root,table,plans,ledger,facts,receipt = ARGV
  puts JSON.generate(SetterAudit.run(root,File.read(table),JSON.parse(File.read(plans)),
    JSON.parse(File.read(ledger)),Digest::SHA256.file(facts).hexdigest,manifest:receipt && JSON.parse(File.read(receipt))))
end
