require_relative "branch_flow"
require "tmpdir"
cases = [
  ["return if x; redirect_to y",["nil","::Integer"]],
  ["redirect_to y if x",["::Integer","nil"]],
  ["return true unless x; raise",["true"]],
  ["raise if x; raise",nil],
  ["if x; redirect_to y; elsif z; head :ok; else; raise; end",["::Integer","true"]],
  ["return false if x; unknown",:hold],
  ["a.each { return true }; redirect_to y",:hold],
  ["render json: obj",:hold],
  ["other.redirect_to y",:hold],
  ["return (x ? true : false); redirect_to y",["true","false"]]
]
input = []
expected = []
cases.each do |src,want|
  tree = Prism.parse("def action; #{src}; end")
  raise unless tree.success?
  ir = catch(:hold) { BranchFlow.lower_branch(tree.value.statements.body.first.body) }
  if want == :hold
    raise src unless String === ir
  else
    raise src if String === ir
    input << ir
    expected << want
  end
end
input << Actions.atom("opaque_effect")
expected << nil
Dir.mktmpdir do |dir|
  file = "#{dir}/branches.json"
  File.write(file,JSON.generate(input))
  log,ok = Open3.capture2("lean","--run","#{__dir__}/Exits.lean",file)
  raise log unless ok.success? && JSON.parse(log.lines.last) == expected
end
puts "branch controls ok"
