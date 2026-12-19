require_relative "hydrator_calls"
root="verification/targets/lobsters/app"
lib=Gem.loaded_specs.fetch("activerecord").full_gem_path+"/lib/active_record"
pin(lib+"/relation.rb","27d13a660dc156078b3307294151dcd7b1065518ac2a06fb7e424cc31983e750")
pin(lib+"/relation/delegation.rb","5aea17891bd27a8999b404b78ea6939d17641235e4eb0d0579a5cb906124ffc8")
controller=pin(root+"/controllers/stories_controller.rb","cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd")
view=pin(root+"/views/stories/show.html.erb","94c52100667c7f327228451428c8dd42e0567d0013649b35225ccb47a5ba7b4e")
hook=File.readlines(root+"/models/comment_vote_hydrator.rb")
raise unless hook[53].strip=="first = @comments[from]" && hook[56].strip.start_with?("yield story,") &&
  view.lines[101].include?("@comments.each_thread") && view.lines[185].include?("@comments.size > 0") &&
  controller.lines[644].include?("@comments = CommentVoteHydrator.new(@comments, @user)")
class ProbeRow
  def story_id = id
  def thread_size = 1
end
stories=ProbeRow.order(:id).to_a
[:stay,:between,:before,:zero].each do |mode|
  relation=ProbeRow.group(:id).order(:id)
  wrapper=CommentVoteHydrator.new(relation,nil)
  raise unless wrapper.size.is_a?(Hash)
  observed=[]
  begin
    wrapper.each_thread(mode==:zero ? [] : stories) do |_,thread|
      raise unless relation.loaded? && thread.length==1
      relation.reset if mode==:before
      observed<<wrapper.size.class
      relation.reset if mode==:between
    end
    raise unless mode==:stay && observed==[Integer]*3
  rescue ArgumentError => e
    raise unless e.message=="comments are not sorted by story"
    expected={between:[Integer]*3,before:[Hash]*3,zero:[]}
    raise unless observed==expected.fetch(mode) && wrapper.size.is_a?(Hash)
  end
  p [mode,observed,wrapper.size.class]
end
rows=File.readlines("#{ARGV.fetch(0)}/thread_size.tsv",chomp:true).map do |line|
  key,sig=line.split("\t")
  type=RBS::Parser.parse_method_type(sig)
  raise unless type.to_s=="() -> ::Integer"
  key
end
raise unless rows==%w[inside reload next]
