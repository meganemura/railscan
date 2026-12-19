require "json"
require "digest"
require "rbs"
base,out,report=ARGV
path="sig/sigfactory/active_model/validations/class_methods.rbs"
sig=File.read("#{base}/#{path}")
orig=sig.lines.grep(/^  def validates: /)
raise unless orig.one?
sites=JSON.parse(File.read(report))["files"].flat_map do |f|
  Array(f["calls"]).filter_map do |c|
    next unless c["method_decls"]==["::ActiveModel::Validations::ClassMethods#validates"]
    raise unless c["arguments"].all?{|x|x["node"]=="sym"} && c["keyword_splats"].empty?
    [f["path"],c["start"],c["keywords"]]
  end
end
deps=%w[normal_hash_each symbol_attribute_list symbol_keywords standard_slice closed_validation_calls unchanged_options default_keys]
held=ENV.fetch("HOLD","").split(",")
active=(deps&held).empty?
line=orig.first.sub("[T] (*untyped attributes","[T, V] (*::Symbol attributes").sub("**untyped","**V").sub(/untyped$/,"::Hash[::Symbol, V]")
sig=sig.sub(orig.first,line+"    | "+orig.first.split(": ",2).last) if active
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{path}",sig)
File.write("#{out}/validation-proof.json",JSON.pretty_generate({sites:,deps:,held:,active:,verified:false}))
