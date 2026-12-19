require_relative "wb_decoder_boundary"
WITH_DATES=DecoderBoundary.check!
# Research-only process. The loaded core and shared overload entries remain unchanged.
require "sigfactory"
require "steep"
require "digest"
require "json"
module ClosedConversion
  path=ARGV.pop
  raise unless Digest::SHA256.file(path).hexdigest=="6f5790cf4f993b0ea2c9cbd1f292a6ca0284e64c9a3507d318e250d020bd4afd"
  E=JSON.parse(File.read(path))
  SITES=E.fetch("facts").map{|f|f.fetch("span")}
  HOLD=ENV.fetch("HOLD","").split(",")
  ACTIVE=SITES.reject{|s| (HOLD & %w[decoder closed kernel mutation iteration 171]).any? || HOLD.include?(s.first.fetch("line").to_s)}
  SEEN=[]
  def type_method_call(node,**kw)
    return super unless kw[:method_name]==:Array
    loc=node.location.expression
    buf=loc.source_buffer
    span=[{"line"=>loc.line,"column"=>loc.column},{"line"=>loc.last_line,"column"=>loc.last_column},"Array"]
    return super unless ACTIVE.include?(span) && Digest::SHA256.hexdigest(buf.source)==E["sha"]
    method=kw.fetch(:method)
    overload=method.overloads.last
    owners=overload.method_defs.map{|d|(d.implemented_in || d.defined_in).to_s}.uniq
    raise owners.inspect unless owners==["::Kernel"]
    shape=Steep::Interface::Shape
    domain=WITH_DATES ? "::decoded_setting" : "::document_value"
    type=checker.factory.method_type(RBS::Parser.parse_method_type("(#{domain}) -> ::Array[#{domain}]"))
    local=shape::MethodOverload.new(type,overload.method_defs)
    entry=shape::Entry.new(overloads:[local],private_method:true,method_name: :Array)
    SEEN << span
    super(node,**kw.merge(method:entry))
  end
end
raise unless (ClosedConversion::HOLD - %w[decoder closed kernel mutation iteration 171 177 191]).empty?
rbs=ARGV.fetch(2)
raise unless Digest::SHA256.file(File.join(ARGV.fetch(1),"facts.json")).hexdigest=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
bundle_sha=Dir.chdir(rbs) do
  Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)
end
require_relative "wb_replay_stage"
if ENV["READER_PROBE"]=="nonnull_control"
  raise unless ENV["DELEGATED_READERS"]=="1" && bundle_sha=="050d532ffa90852defcd040d4177bcf7d27e36ac6d482a97afc947d2d77ecb42"
  ReplayStage.validate!(WITH_DATES,ENV,ReplayStage::IMAGES.fetch(15))
else
  ReplayStage.validate!(WITH_DATES,ENV,bundle_sha)
end
if ENV["BOOK_WRITE"]
  raise unless ENV["WRITERS"]=="1"
  require_relative "wb_book_write"
end
require_relative "wb_fts_text" if ENV["FTS_TEXT"]=="1"
require_relative "wb_leaf_edge" if ENV["LEAF_EDGE"]
if WITH_DATES
  if ENV["PAIR"]=="1"
    require_relative "wb_reflect_key" if ENV["REFLECT_KEY"]=="1"
    require_relative "wb_dispatch_bound" if ENV["DISPATCH_BOUND"]
    require_relative "wb_missing_key" if ENV["ABSENT_KEY"]=="1"
    require_relative "wb_pair_guard" if ENV["PAIRED_NIL"]=="1"
    require_relative "wb_fresh_reader" if ENV["FRESH_ROLE"]=="1"
    raise unless Digest::SHA256.file(rbs+".json").hexdigest=="f2e6a1c9353a31db4e7ab9449aec402d6e0ed3191779a0c21407c9455a9a8250"
  else
  raise unless Digest::SHA256.file(rbs+".json").hexdigest=="67f0009c2bbfcd38a00e518bdac431e383c6b3a7780b386f5ef5b95824569566"
  end
else
raise unless Digest::SHA256.file(rbs+".json").hexdigest=="327ca2d566345bf6f8fafa85a7b8e7b3bad592a05d6a76d717e5fb8a18c10323"
raise unless Digest::SHA256.file(rbs+"/oauth/client_metadata_document.rbs").hexdigest=="13dc7981f0a63efccd526cf1f66cdb5bd6302de06d613664da7e38af46bdbe1b"
raise unless Digest::SHA256.file(rbs+"/embed_provider.rbs").hexdigest=="efaa08920e695d646df5d5b06c739fad0af5e22e9da910774a3bf145a3583329"
end
if ENV["SELECT_WITNESS"]=="1"
  raise unless ENV["DELEGATED_READERS"]=="1" && !ENV["READER_PROBE"]
  require_relative "wb_select_witness"
  Steep::TypeConstruction.prepend(SelectWitness) if SelectWitness.validate!(ARGV.first,ENV.fetch("SELECT_HOLD","").split(","))
end
if ENV["EXPECT_SINGLE"]
  require_relative "wb_expect_single"
  ExpectSingle.validate!(ARGV.first)
  Steep::TypeConstruction.prepend(ExpectSingle)
end
if %w[pair empty].include?(ENV["CALLBACK_PAIR"])
  raise unless ENV["HOST_EDGE"]=="1"
  require_relative "wb_callback_pair"
  CallbackPair.validate!(ARGV.first)
  callback_report=ARGV.fetch(3)+"-after.json"
  Steep::TypeConstruction.prepend(CallbackPair)
end
ENV["MODE"]="after"
if WITH_DATES && ENV["PAIR"]=="1" && ENV["SHAPE"]=="1"
  require_relative "wb_pair_shape"
  Steep::TypeConstruction.prepend(LiteralPairShape)
end
Steep::TypeConstruction.prepend(ClosedConversion)
load File.join(__dir__,"wb_steep.rb")
raise ClosedConversion::SEEN.inspect unless ClosedConversion::SEEN.uniq.to_set==ClosedConversion::ACTIVE.to_set
if callback_report
  observed=CallbackPair::OBSERVED.uniq
  raise unless observed.one?
  File.write(callback_report+".branch",JSON.generate([observed.first,Digest::SHA256.file(callback_report).hexdigest]))
end
