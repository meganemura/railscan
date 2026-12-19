require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
proof=JSON.parse(File.read(out+".json"))
%w[callbacks host OauthTestHelper].each do |dep|
  %w[oauth_test_helper client_metadata_document_test_helper].each do |stem|
    path=out+"-"+dep+"/"+stem+".rbs"
    row=File.readlines(path).find{|l|l.include?("def self.included:")}
    missing=dep=="host" || (dep=="OauthTestHelper" && stem=="oauth_test_helper")
    raise unless row.include?("singleton(::ActiveSupport::TestCase)")==!missing
    raise unless row.include?("::Array[::Class]")==(!missing && dep!="callbacks")
  end
end
# Registration and execution can have unrelated return values.
parent=Class.new
children=[Class.new(parent)]
targets=children.prepend(parent)
raise unless targets.reverse_each{|c|:block}.equal?(targets)
raise unless targets.reverse_each{|c|break :other}==:other
