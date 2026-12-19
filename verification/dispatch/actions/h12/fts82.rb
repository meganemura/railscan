require "json"
root = ARGV.fetch(0)
ARGV.replace([root,"#{root}/inventory82.json"])
load File.join(__dir__,"send_inventory.rb")
inventory = JSON.parse(File.read(ARGV[1]))
file = "app/models/full_text_search.rb"
src = File.read("#{root}/#{file}")
held = ENV.fetch("HOLD","").split(",")
sites = inventory.fetch("sites").select { |s| s["path"] == "#{root}/#{file}" }
raise unless sites.size == 2 && sites.map { |s| s.fetch("entries") }.uniq.size == 1
entries = sites.first.fetch("entries")
raise if entries.empty?
common = %w[closed_includes callback_receiver_identity stable_lookup]
edges = []
rows = []
Prism.parse(src).value.breadth_first_search do |node|
  next false unless Prism::CallNode === node && %w[record.public_send(c) record.id record.class.table_name].include?(node.slice)
  offset = node.location.start_offset
  callback = node.location.start_line <= 14 ? :create : node.location.start_line <= 28 ? :update : :destroy
  cases = entries.flat_map do |entry|
    owner = entry.fetch("owner")
    path = "#{root}/sig/sigfactory/#{File.basename(entry.fetch("path"),".rb")}.rbs"
    text = File.read(path)
    block = text[/^class ::#{Regexp.escape(owner)} < ::ApplicationRecord\n.*?^end$/m] or raise
    cols = node.name == :public_send ? entry.fetch("selectors") : [node.name.to_s]
    cols.map do |col|
      deps = common + ["#{owner}##{col}",callback.to_s]
      deps += %w[no_column_array_mutation public_reader] if node.name == :public_send
      if node.name == :table_name
        deps << "standard_table_name"
        type = "String"
      else
        decls = block.lines.grep(/ def #{Regexp.escape(col)}:/)
        type = decls.first[/\(\) -> ::(String|Integer)\??$/,1] if decls.one?
      end
      {owner:,col:,type:,deps:,pin:Digest::SHA256.hexdigest(text),valid:!!type && !held.intersect?(deps)}
    end
  end
  edges << {offset:,callback:,cases:}
  if cases.all? { |c| c[:valid] }
    types = cases.map { |c| c[:type] }.uniq
    types << "nil" unless node.name == :table_name
    rows << "#{offset}\tcallback:#{node.slice}\t#{types.join("|")}"
  end
  false
end
raise unless edges.size == 8
File.write("#{root}/fts82-proof.json",JSON.pretty_generate({edges:,held:,file:}))
File.write("#{root}/fts.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/prefts.tsv",File.read("tmp/pre-fts82.tsv"))
ARGV.replace([root,"prefts","fts"])
load File.join(__dir__,"merge_sites.rb")
