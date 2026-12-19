require_relative "memo_branch"
root,saved=ARGV
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
path="app/models/search.rb"
controller=Prism.parse_file("#{root}/app/controllers/search_controller.rb").value
fn=all(controller,Prism::DefNode).find { _1.name==:index }
raise unless branch(fn,root,facts)
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p("#{dir}/app/models")
  FileUtils.cp("#{root}/app/models/comment_vote_hydrator.rb","#{dir}/app/models")
  source=File.binread("#{root}/#{path}")
  ["@what = :stories","@results = [nil]","@what ||= :comments"].each do |extra|
    modified=source.sub("@results ||= perform!", "@results ||= perform!\n    #{extra}\n    @results")
    File.binwrite("#{dir}/#{path}",modified)
    facts["inputs"]["files"][path]=Digest::SHA256.hexdigest(modified)
    raise if branch(fn,dir,facts)
  end
end
class Cache
  attr_accessor :tag
  def rows
    @rows ||= tag==:stories ? [1] : ["other"]
  end
end
c=Cache.new
c.tag=:comments
c.rows
c.tag=:stories
raise unless c.rows==["other"]
