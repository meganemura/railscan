require "sigfactory"
require "sigfactory/scarp_project"
require "digest"

# Conditional sensitivity only. A checker declaration is not a runtime lookup.
class NonreturnReplay < Sigfactory::ScarpProject
  attr_reader :witnesses
  def run(files, exclude)
    @exclude=exclude
    @witnesses=[]
    @files=files
    @with_results=true
    @trees={}
    results
  end

  def body_ends_in(file,root,parents)
    @current=file
    super
  end

  def partial_result?(body, check)
    super(body,lambda do |node,bottom|
      next check.call(node,bottom) unless node.type==:send && node.children[0].nil? && node.children[1]==:raise
      calls=@current.fetch("calls",[]).select{|c|!c["built"] && range_in(c)==range_of(node) && c["method_name"]=="raise"}
      c=calls.first
      next check.call(node,bottom) unless calls.one? && c["kind"]=="typed" && c["return_type"]=="bot" &&
        c["method_decls"]==["::Kernel#raise"] && c["self_type"] && c["receiver_type"]=="self" && c["receiver"].nil?
      path=@current.fetch("path")
      next check.call(node,bottom) if @exclude==c["self_type"] || @exclude=="all"
      @witnesses<<[path,range_of(node),c["self_type"],Digest::SHA256.file(File.join(@root,path)).hexdigest]
      false
    end)
  end
end

files=JSON.parse(File.read(ARGV.fetch(0)))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}
project=NonreturnReplay.new(File.expand_path(ARGV.fetch(1)))
base=project.run(files,"all")
runs=[nil,ENV.fetch("HOLD","::AboutController")].map do |exclude|
  rows=project.run(files,exclude)
  raise unless rows.size==base.size
  changed=base.zip(rows).filter_map do |a,b|
    next if a==b
    raise unless a.body=="untyped" && a.name==b.name && a.path==b.path && a.line==b.line
    [b.owner,b.name,b.line,b.body,b.returns]
  end
  sites=project.witnesses.uniq
  p [exclude,rows.size,sites.size,changed.size,rows.count{|r|r.body=="untyped"}]
  {exclude:,sites:,changed:,verified:false,requires:%w[stable_native_Kernel_raise complete_receiver_set no_refinement no_prepend_override no_redefinition no_singleton_override]}
end
File.write(ARGV.fetch(2),JSON.pretty_generate(runs))
