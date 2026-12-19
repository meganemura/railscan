require "digest"
require "json"
# Build a content index. Contract numbering, source line moves, rankings
# and revision identifiers are metadata, not semantic changes.
def digest(s) = Digest::SHA256.hexdigest(s)
files=Dir["src/*"].to_h { |p| [File.basename(p),digest(File.binread(p))] }
specs=JSON.parse(File.read("src/contracts.json")).fetch("contracts")
common=files.reject { |file,_| file=="contracts.json" || File.readlines("ledger.tsv").any? { |l| l.split("\t")[1].start_with?(file+":") } }
index={}
seen=Hash.new(0)
File.readlines("ledger.tsv",chomp:true).drop(1).each do |l|
  r=l.split("\t",-1)
  name=r[0].sub(/^Contract\.\d+\./,"Contract.")
  key=[name,seen[name]+=1].join("@")
  file=r[1].split(":").first
  body=file=="contracts.json" ? specs.fetch(r[0].split(".")[1].to_i-1) : files.fetch(file)
  deps=case r[3]
  when "dispatch" then %w[reflect contracts definitions]
  when "entry" then %w[parameters project]
  when "exit" then %w[results overloads]
  when "state" then %w[assigned changed_reads]
  end
  if file=="contracts.json"
    pattern=ENV.fetch("MODEL_DIR","models")+"/verification__contracts__gems__"+name.delete_prefix("Contract.").split(":").first.gsub("/","__")+"__*.rb"
    body=[body,Dir[pattern].sort.map { digest(File.binread(_1)) }]
  end
  index[key]=digest(JSON.generate([r[2..10],body,common.sort,deps.map { files[_1+".rb"] },files["workspace.rb"],files["signatures.rb"]]))
end
old=ARGV.empty? ? {} : JSON.parse(File.read(ARGV.first))
File.write("index.json",JSON.pretty_generate(index))
File.open("delta.tsv","w") do |f|
  f.puts "rule\tchange"
  (index.keys|old.keys).each do |k|
    next if old[k]==index[k]
    f.puts [k,!index.key?(k) ? "deleted" : old.key?(k) ? "modified" : "added"].join("\t")
  end
end
puts "delta #{File.foreach("delta.tsv").count-1}"
