require_relative "wb_variable_delta"
require "json"
require "digest"
require "prism"
root,full,out,*args=ARGV
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
inputs=JSON.parse(File.read(full+"/facts.json"))["inputs"]["files"]
raise unless args.size==4
reports=args.each_slice(2).map do |path,delta|
  d=JSON.parse(File.read(delta))
  raise unless %w[missing added held drift].all?{|k|d.fetch(k).empty?}
  changes=%w[errors_added errors_removed].map do |k|
    entries=d.fetch(k)
    raise unless entries.all?{|(_,r),n|r["code"]=="Ruby::BlockTypeMismatch" && n==1}
    normalized(entries)
  end
  raise unless changes.uniq.one?
  files=JSON.parse(File.read(path)).fetch("files").to_h{|f|[f["path"],f]}
  d.fetch("gains").map do |file,start,finish,name|
    raise unless %w[before_action skip_before_action].include?(name)
    rows=files.fetch(file).fetch("calls").select{|r|r.values_at("start","end","method_name")==[start,finish,name]}
    raise unless rows.one?
    row=rows.first
    raise unless row["kind"]=="typed" && row["method_decls"]==["::AbstractController::Callbacks::ClassMethods##{name}"]
    src=File.binread(root+"/"+file)
    raise unless Digest::SHA256.hexdigest(src)==inputs.fetch(file)
    ast=Prism.parse(src)
    raise unless ast.success?
    matches=[]
    ast.value.breadth_first_search do |n|
      if Prism::CallNode===n && n.name.to_s==name
        l=n.location
        matches<<n if [l.start_line,l.start_column,l.end_line,l.end_column]==[start["line"],start["column"],finish["line"],finish["column"]]
      end
      false
    end
    raise [file,start,finish].inspect unless matches.one?
    n=matches.first
    raise if n.block || n.receiver
    pos=n.arguments.arguments.dup
    pos.pop if Prism::KeywordHashNode===pos.last
    raise unless (1..3).cover?(pos.size) && pos.all?{|a|Prism::SymbolNode===a}
    expected="["+Array.new(pos.size,"::Symbol").join(", ")+"]"
    raise unless row["return_type"]==expected
    [file,n.location.start_offset,n.location.end_offset,name,pos.map(&:unescaped),expected]
  end.sort
end
raise unless reports.first.size==50 && reports.uniq.one?
File.write(out,JSON.pretty_generate({sites:reports.first,boot:,verified:false,rename:false,
  scope:"registration only; later lookup, skips and filter execution require separate evidence"}))
puts reports.first.map{|r|r[4].size}.tally
