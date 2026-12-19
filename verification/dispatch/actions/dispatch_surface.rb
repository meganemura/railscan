# Source inventory only. No claim of runtime coverage or targets.
require "prism"
require "json"
require "digest"
root,out=ARGV
rows=[]
files=Dir.glob("{app,lib}/**/*.rb",base:root).sort.to_h do |path|
  full=File.join(root,path)
  tree=Prism.parse_file(full)
  raise path unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n
      args=n.arguments&.arguments.to_a
      recv=n.receiver
      kind=if %i[send __send__ public_send method public_method].include?(n.name)
        if n.name==:send && recv && !recv.is_a?(Prism::SelfNode) && args.one? && Prism::LocalVariableReadNode===args.first
          "explicit_send_local"
        else
          "other_reflection"
        end
      elsif recv.nil? && args.one? && Prism::KeywordHashNode===args.first
        "bare_keywords"
      elsif recv.nil? && args.any?{|a|Prism::InstanceVariableReadNode===a}
        "ivar_argument"
      elsif recv.nil?
        "implicit"
      else
        "explicit"
      end
      rows<<[path,n.location.start_offset,n.location.end_offset,n.name,kind]
    end
    false
  end
  [path,Digest::SHA256.file(full).hexdigest]
end
counts=rows.map(&:last).tally
File.write(out,JSON.generate({counts:,files:,rows:,verified:false,rename:false}))
p [files.size,rows.size,counts]
