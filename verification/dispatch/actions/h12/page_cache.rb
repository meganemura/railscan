require "prism"
require "json"
require "digest"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
rows=[]
store=JSON.parse(File.read("#{out}/store-flow.json"))
[["stories","Story",5,"cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"],
 ["topics","Topic",8,"606d9130a1b69fc4c84a714c3f2b33241899c8a9efe2c9615a85a18bd1cc50ef"]].each do |prefix,model,count,pin|
  file="#{prefix}_controller"
  source=File.read("#{out}/app/controllers/#{file}.rb")
  raise unless Digest::SHA256.hexdigest(source)==pin
  writers=[]
  Prism.parse(source).value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:get_from_cache
      body=n.block.body.body
      raise unless !n.receiver && body.one? && Prism::CallNode===body.first && body.first.name==:paginate && !body.first.receiver
      writers<<[n.location.start_offset,n.arguments.slice,body.first.slice]
    end
    false
  end
  raise unless writers.size==count
  sig=File.read("#{base}/#{file}.rbs")
  tuple="[::Array[::#{model}], bool]"
  needs=%W[closed_#{prefix} paginate_#{prefix} clean_#{prefix} roundtrip no_mutation stable_entry]
  active=store.dig("active","cache") && (held & needs).empty? && sig.lines.any?{|l|l.include?("private def paginate:") && l.end_with?(" -> #{tuple}\n")}
  if active
    raise unless sig.sub!("private def get_from_cache: (?untyped opts) ?{ (?) -> untyped } -> untyped","private def get_from_cache: (?untyped opts) { (?::String, ?untyped) -> #{tuple} } -> #{tuple}")
  end
  File.write("#{out}/sig/sigfactory/#{file}.rbs",sig)
  rows<<{file:,pin:,writers:,needs:,tuple:,active:,verified:false}
end
File.write("#{out}/page-cache-flow.json",JSON.pretty_generate({store:,rows:,held:}))
