require 'sigfactory'
require 'sigfactory/scarp_project'
require 'sigfactory/changed_reads'
require 'rbs'
include Sigfactory
%w[allbool check1764].each do |folder|
  root="../dispatch1526/tmp/#{folder}"
  fs=JSON.parse(File.read("../dispatch-scarp/tmp/#{folder}-baseline-on.json"))["files"].select{|f|f["kind"]=="ruby"}
  raise unless fs.all?{|f|f["status"]=="typed" && f["unchecked"].empty?}
  texts=fs.to_h{|f|[f["path"],File.read("#{root}/#{f["path"]}")]}
  calls=fs.flat_map{|f|ScarpProject.calls_from(f)}
  pure=Set.new
  Dir.glob("#{root}/sig/sigfactory/**/*.rbs").each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
      next unless decl.respond_to?(:members)
      decl.members.each do |m|
        next unless RBS::AST::Members::MethodDefinition===m && m.annotations.any?{|a|a.string=="pure"}
        pure << "#{decl.name}##{m.name}"
      end
    end
  end
  data={"pure"=>[pure,pure,{}]}
  if folder=="allbool" && File.file?("tmp/lb-sets.json")
    columns,readers,writes=JSON.parse(File.read("tmp/lb-sets.json"))
    data["archive_readonly"]=[pure,readers.to_set,{}]
    data["archive"]=[columns.to_set,readers.to_set,{}]
    data["archive_columns"]=[columns.to_set,readers.to_set,writes.transform_values(&:to_set)]
  end
  if folder=="check1764"
    pure67,read67,writes67=JSON.parse(File.read("tmp/wb-sets.json"))
    data["facts"]=[pure67.to_set,read67.to_set,writes67.transform_values(&:to_set)]
  end
  data.each do |key,args|
    rows=ChangedReads.of(texts,calls,*args)
    p [folder,key,fs.size,calls.size,args.first.size,calls.count{|c|c.reached.any?{|t|args.first.include?(t)}},rows.size]
    File.write("tmp/#{folder}-#{key}-#{ARGV.first}.json",JSON.generate(rows.map(&:to_h)))
  end
end
