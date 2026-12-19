require "sigfactory"
require "sigfactory/scarp_project"
require "tmpdir"
Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile","target :probe do\n check 'a.rb'\n signature 'a.rbs'\nend\n")
  bodies={
    direct:"while b; break x; end",
    written:"@slot = while b; break x; end",
    indirect:"z=while b; break x; end; @other=z",
    grouped:"@group=(while b; break x; end)",
    branchwrite:"@branch=(b ? (while b; break x; end) : 1)",
    returned:"return (while b; break x; end)",
    branched:"if b; while b; break x; end; else; 1; end",
    post:"begin; break x; end until b",
    nested:"while b; [1].each { break x }; break; end",
    early:"y=while b; break x; end; return y if b; 1",
    normal:"while b; break; end",
    copied:"y=while b; break x; end; z=y; z",
    rescued:"begin; while b; break x; end; rescue; 1; end",
    wrapped:"[while b; break x; end]",
    op:"@state ||= while b; break x; end"
  }
  File.write("#{dir}/a.rb","class LoopProbe\n"+bodies.map{|k,v|"def #{k}(b,x); #{v}; end\n"}.join+"end\n")
  File.write("#{dir}/a.rbs","class LoopProbe\n"+bodies.keys.map{|k|"def #{k}: (bool, untyped) -> untyped\n"}.join+"end\n")
  [Sigfactory::Project,Sigfactory::ScarpProject].each do |klass|
    pr=klass.new(dir)
    pr.reading([])
    p klass
    p pr.results(["a.rb"]).map{|r|[r.name,r.body,r.returns]}
    p pr.assignments(["a.rb"]).map{|a|[a.name,a.type]}
  end
end
