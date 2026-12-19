require_relative "writer_identity"

def calls(body)
  tree = Prism.parse("module M; class C; #{body}; end; end")
  raise unless tree.success?
  hits = []
  WriterIdentity.collect(tree.value.statements) { |o,n,_| hits << [o,n] }
  hits
end
raise unless calls("mattr_accessor :kind, default: nil")==[["M::C","kind="]]
raise unless calls("cattr_writer :kind; def self.kind=(val); false; end").empty?
raise unless calls("cattr_writer :kind, instance_writer: false").empty?
raise unless calls("mattr_accessor dynamic").empty?
raise unless calls("other.mattr_writer :kind").empty?
raise if WriterIdentity.transform("class ::C\n  def kind=: (String val) -> String\nend\n","C","kind=",false)
if ARGV.first
  raise unless Digest::SHA256.file(ARGV.first).hexdigest==WriterIdentity::API
  load File.expand_path(ARGV.first)
  class Sample
    mattr_accessor :setting
    cattr_writer :choice
  end
  [Sample,Sample.new].product([:setting=,:choice=],[nil,false,1,"s",Object.new,-> { 1 }]).each do |recv,name,value|
    raise unless recv.public_send(name,value).equal?(value)
  end
  class Custom < Sample
    def setting=(val)
      nil
    end
  end
  raise unless Custom.new.public_send(:setting=,1).nil?
end
puts "writer tests OK"
sig = "class ::C\n  def self.kind: () -> ::String\n  def kind=: (untyped val) ?{ (?) -> untyped } -> untyped\nend\n"
raise if WriterIdentity.transform(sig,"C","kind=",false)
raise unless WriterIdentity.transform(sig.sub("::String","untyped"),"C","kind=",false)
