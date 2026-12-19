# A config.before hook stubs a let through a local that holds self, or
# through itself, so the example reads the stub, not the let's block.
# The values are what rspec-core 3.13 and rspec-mocks 3.13 give at run time.
# [name, nil, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "spec/rails_helper.rb" => "require \"rspec/rails\"\nRSpec.configure do |config|\n  config.before(:each, :j22) do\n    me = self\n    allow(me).to receive(:x).and_return(\"s\")\n  end\n  config.before(:each, :j23) do\n    allow(itself).to receive(:x).and_return(\"t\")\n  end\nend\n",
    "spec/models/probe_spec.rb" => "require \"rails_helper\"\n\nRSpec.describe \"j22\", :j22 do\n  let(:x) { 1 }\n  it { x }\nend\n\nRSpec.describe \"j23\", :j23 do\n  let(:x) { 1 }\n  it { x }\nend\n\nRSpec.describe \"j0\" do\n  let(:x) { 1 }\n  it { x }\nend\n"
  }
}.freeze
CASES = [
  ["J22 config.before allow through a local self", nil, "\"s\"", "Sigfactory::Specs::Group*L3#x"],
  ["J23 config.before allow(itself)", nil, "\"t\"", "Sigfactory::Specs::Group*L8#x"],
  ["J0 control", nil, "1", "Sigfactory::Specs::Group*L13#x"]
].freeze
