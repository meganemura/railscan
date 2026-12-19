require "json"
base,full,missing,*dirs=ARGV
def rows(dir)
  Dir[dir+"/client_metadata_document_test_helper{,/**/*}.rbs"].sort.flat_map { File.readlines(_1) }
end
raise unless rows(base)==rows(missing)
raise unless dirs.map { (rows(full)-rows(_1)).size }==[2,4,2,1,2]
def forward
  yield self
end
def chunks(value)
  value.scan(/.{1,1024}/m).each { yield _1 }
end
[nil,false,"s",1].each do |expected|
  raise unless forward { expected }==expected
  raise unless chunks("x") { expected }==["x"]
end
raise unless chunks("x") { break :early }==:early
begin
  forward
  raise
rescue LocalJumpError
end
