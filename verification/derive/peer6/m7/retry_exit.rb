require_relative "forward_catalog"
app,rbs=ARGV
decls=RBS::Parser.parse_signature(pin(rbs,"bfeadf5ec61f4a3844228b20043979b64c9ac801cff5c0c1385e6cb1148ab3f2")).last
module Utils
  def self.random_str(n) = "x"*n
end
cases={"Invitation"=>["invitation","dd994baf8dff359689cb28b522a9500c65bb56d786b65d68f89cee6c7618a94d"],
       "InvitationRequest"=>["invitation_request","ce50b7a547a5c069ecd17e97f08638e3a59c562229c24897d797d178a7b2ff61"]}
cases.each do |name,(file,hash)|
  src=pin("#{app}/app/models/#{file}.rb",hash)
  parsed=Prism.parse(src)
  raise unless parsed.success?
  owner=parsed.value.statements.body.first
  raise unless owner.name.to_s==name
  methods=owner.body.body.grep(Prism::DefNode).select{|n|n.name==:create_code}
  expected=<<~RUBY.chomp
    def create_code
        10.times do
          self.code = Utils.random_str(15)
          return unless #{name}.exists?(code: code)
        end
        raise "too many hash collisions"
      end
  RUBY
  raise unless methods.one? && methods.first.slice==expected
  sigs=decls.select{|d|d.name.to_s=="::#{name}"}.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:instance && m.name==:create_code}
  raise unless sigs.one? && !sigs.first.overloading? && sigs.first.overloads.map{|o|o.method_type.to_s}==["() -> nil"]
  raise if Object.const_defined?(name)
  k=Object.const_set(name,Class.new)
  k.attr_accessor :code
  k.class_eval(methods.first.slice)
  (0..10).each do |count|
    tries=0
    k.define_singleton_method(:exists?) { |code:| raise unless code=="x"*15; (tries+=1)<=count }
    value=begin
      k.new.create_code
    rescue RuntimeError => e
      raise unless e.message=="too many hash collisions"
      :raised
    end
    raise unless tries==[count+1,10].min && value==(count==10 ? :raised : nil)
  end
  puts "#{name}: 10 nil, 1 raised"
end
