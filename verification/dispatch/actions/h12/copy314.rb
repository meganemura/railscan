require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
held=ENV.fetch("HOLD","").split(",")
path="app/models/concerns/email_blocklist_validation.rb"
mod=Prism.parse(src.fetch(path)).value.statements.body.first
d,copy=mod.body.body.last(2)
raise unless Prism::DefNode===d && copy.name==:module_function && copy.receiver.nil? && copy.arguments.arguments.first.unescaped==d.name.to_s
raise unless d.name==:email_on_blocklist? && d.body.rescue_clause.statements.slice=="false"
calls=[]
hosts=[]
src.each do |file,body|
  next unless body.include?(mod.constant_path.slice) || body.include?(d.name.to_s)
  Prism.parse(body).value.breadth_first_search do |n|
    if Prism::CallNode===n
      hosts<<[file,n.location.start_line] if n.slice=="include #{mod.constant_path.slice}"
      calls<<[file,n.location.start_line,n.receiver&.slice] if n.name==d.name
    end
    false
  end
end
raise unless hosts.size==3 && calls.size==2
proof=[]
edit=lambda do |name,changes|
  sig=File.read("tmp/pre314-#{name}.rbs")
  changes.each do |pattern,after,deps|
    lines=sig.lines.grep(pattern)
    raise unless lines.one?
    active=!held.intersect?(deps)
    sig.sub!(lines.first,lines.first.sub(pattern,after)) if active
    proof<<{name:,before:lines.first,after:,deps:,active:}
  end
  File.write("#{root}/sig/sigfactory/#{name}.rbs",sig)
end
edit.call("email_blocklist_validation",[
  [/(?<=def self\.email_on_blocklist\?: \(untyped email\) \?\{ \(\?\) -> untyped \} -> )untyped$/, "bool",
   %w[module_function_copy prior_body singleton_unchanged core_false core_file_read core_each_line enum_include ordinary_control]]
])
hash="::Hash[::String, ::Array[(::String | nil)]]"
deps=%w[core_file_read string_ops array_split group_by transform_values comment_text closed_groups ordinary_control]
edit.call("banned_ips_controller",[
  [/^  def index: .*$/, "  def index: () ?{ (?) -> untyped } -> (#{hash} | ::String | nil)",deps+%w[rescue_assignment stable_flash]]
])
File.write("#{root}/copy314-proof.json",JSON.pretty_generate({pins:,path:,original:d.location.start_line,copy:copy.location.start_line,hosts:,calls:,proof:}))
