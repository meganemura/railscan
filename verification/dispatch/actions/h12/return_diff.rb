require "json"
root,out,archive=ARGV
sources=(Dir["#{root}/app/**/*.rb"]+Dir["#{archive}/extras/*.rb"]).map{|f|File.basename(f)}
rows=[]
Dir["#{root}/sig/sigfactory/**/*.rbs"].sort.each do |path|
  relative=path.delete_prefix(root+"/")
  before=File.readlines(path)
  after=File.readlines(File.join(out,relative))
  next if before==after
  (before-after).each do |old|
    next if old.include?("forwards_to:")
    next unless old.end_with?(" -> untyped\n") && old.include?("def ")
    prefix=old.delete_suffix("untyped\n")
    found=(after-before).select{|s|s.start_with?(prefix)}
    next if found.empty?
    raise path unless found.one? && before.count(old)==1
    name=old.split("def ").last.split(":").first
    scope=before.take(before.index(old)).reverse.find{|l|l.match?(/^(class|interface|module) /)}
    source=File.basename(path,".rbs")+".rb"
    role=if scope.start_with?("interface ") || !sources.include?(source)
      "outside_app"
    else
      "app"
    end
    rows<<{relative:,name:,role:,before:old.strip,after:found.first.strip}
  end
end
p rows.map{|r|r[:role]}.tally
File.write("#{out}/return-diff.json",JSON.pretty_generate(rows))
