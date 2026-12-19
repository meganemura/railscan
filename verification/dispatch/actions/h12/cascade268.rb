load File.join(__dir__,"widen266.rb")
root=ARGV.fetch(0)
proof=JSON.parse(File.read("#{root}/widen266.json"))
base=File.binread("tmp/pre253.tsv")
abort unless Digest::SHA256.hexdigest(base)=="286f75fd4d8c8a9ec6c7f3aa3f8cca3818c4b355ee4df9f8a5094db6bf5d0229"
lost=[]
routes=JSON.parse(File.read("#{root}/route262.json"))["rows"]
use_routes=ENV["LOCAL_ROUTE"]=="1" && !ENV.fetch("HOLD","").split(",").include?("other_entries")
retained=[]
records=base.split("\0",-1).map do |record|
  head,src=record.split("\n\n",2)
  next record unless src
  path,*rows=head.lines.map(&:chomp)
  model=case path
  when "app/controllers/comments_controller.rb" then "Comment"
  when "app/controllers/stories_controller.rb","app/controllers/mod/stories_controller.rb","app/controllers/suggestions_controller.rb" then "Story"
  else next record
  end
  summary=proof.find{|p|p["model"]==model}
  next record if summary["missing"].empty? && summary["type"]!="untyped"
  abort unless File.binread("#{root}/#{path}")==src
  name=model.downcase
  tree=Prism.parse(src.force_encoding("UTF-8"))
  abort unless tree.success?
  klass=tree.value.statements.body.grep(Prism::ClassNode).first
  callback=src.include?("before_action :find_story!")
  methods=klass.body.body.grep(Prism::DefNode).select do |d|
    callback || d.breadth_first_search{|n|Prism::CallNode===n && n.name.to_s=="find_#{name}"}
  end
  kept=rows.reject do |r|
    offset,local,*_=r.split("\t")
    next false unless [name,"@#{name}"].include?(local)
    owner=methods.find{|d|d.location.start_offset<=offset.to_i && offset.to_i<d.location.end_offset}
    next false unless owner
    if use_routes && callback && summary["type"]!="untyped"
      group=routes.select{|q|q["host"]==klass.constant_path.slice && q["action"]==owner.name.to_s}
      if group.any? && group.all?{|q|q["scalar"]}
        retained<<[path,owner.name,r,group.map{|q|q["label"]}]
        next false
      end
    end
    lost<<[path,owner.name,r]
    true
  end
  ([path,*kept].join("\n")+"\n\n"+src).b
end
File.binwrite("#{root}/merged.tsv",records.join("\0"))
File.write("#{root}/cascade268-proof.json",JSON.pretty_generate({lost:,retained:}))
p lost.map(&:first).tally
