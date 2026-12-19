require_relative "error_guard"
require "fileutils"
# Produce only an isolated copy for a checker capability experiment.
root,overlay,out=ARGV
raise if File.exist?(out)
path="app/controllers/stories_controller.rb"
source=File.binread("#{root}/#{path}")
tree=Prism.parse(source)
raise unless tree.success?
lookup=JSON.parse(File.read(overlay+".json")).fetch("added").first
raise unless Digest::SHA256.file("#{root}/#{lookup["path"]}").hexdigest==lookup["sha"]
rows=[]
tree.value.breadth_first_search do |node|
  if Prism::DefNode===node && (proof=implied_guard(node)) && proof[:callee].to_s==lookup["name"]
    check=node.body.body[1].predicate
    raise unless Prism::LocalVariableReadNode===check && check.name==proof[:flag]
    if ENV["GUARD"]=="continuation"
      rows<<proof.merge(at:proof[:after],guard_line:node.body.body[1].location.end_line,insert:"; return unless #{proof[:local]}")
    else
      rows<<proof.merge(at:check.location.end_offset,guard_line:check.location.start_line,insert:" || !#{proof[:local]}")
    end
  end
  false
end
raise unless rows.size==2
copy=source.dup
rows.sort_by { _1[:at] }.reverse_each { |r| copy.insert(r[:at],r[:insert]) }
raise unless Prism.parse(copy).success? && source.lines.size==copy.lines.size
FileUtils.mkdir_p("#{out}/app")
FileUtils.cp_r("#{root}/app/controllers","#{out}/app")
File.binwrite("#{out}/#{path}",copy)
File.write("#{out}/guard.json",JSON.pretty_generate({rows:,path:,original:Digest::SHA256.hexdigest(source),
  changed:Digest::SHA256.hexdigest(copy),verified:false,assumptions:["ordinary truthiness, no override of ! on truthy receiver",
    "no binding writes or nonlocal control; for experiment only; no application patch"]}))
